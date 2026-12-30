#!/usr/bin/env python3
"""Claude Code PreToolUse hook (Bash): ask before a `git push` to the default or a guarded branch.

Guarded means that GitHub restricts direct pushes to it: classic branch protection, or a ruleset that
requires a pull request, status checks or a merge queue. A ruleset that only wants signed commits does
not count, because it covers every branch of an organization.

Reads the hook JSON on stdin and prints a decision, or nothing when the push is fine:
  - "ask" when the push needs the user's approval, or when it is not known if the branch is guarded.
  - "deny" when the command does not show where the push goes. The agent can fix that by writing the
    push out, so it is not a question for the user.
A safety net, not a sandbox: it does not see a push inside a script, an alias, `bash -c` or `eval`.
"""

import json
import os
import re
import subprocess
import sys
from urllib.parse import quote

sys.dont_write_bytecode = True  # no __pycache__ next to the hooks
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))  # python3 -I leaves this folder out
from shell_commands import commands_in  # noqa: E402

DEFAULT_NAMES = {"main", "master"}
GUARD_RULES = {"pull_request", "required_status_checks", "merge_queue", "required_deployments", "update"}
GIT_VALUE_OPTIONS = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--config-env"}
PUSH_VALUE_OPTIONS = {"-o", "--push-option", "--repo", "--receive-pack", "--exec"}


class Unclear(Exception):
    """The command does not show where the push goes."""


class Unknown(Exception):
    """The target is clear, but not whether it is guarded."""


def run(args, cwd=None, timeout=6):
    """Run a command. Returns (exit code, stdout, stderr); a failed start or a timeout is code 1."""
    try:
        done = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=timeout)
        return done.returncode, done.stdout.strip(), done.stderr.strip()
    except (OSError, subprocess.TimeoutExpired) as error:
        return 1, "", str(error)


class Repo:
    """The checkout a push runs in, with the branch an earlier `git checkout` in the command set."""

    def __init__(self, path, branch=None):
        self.path, self.checked_out = path, branch

    def git(self, *args):
        code, out, _ = run(["git", *args], cwd=self.path)
        return out if code == 0 else ""

    def has_branch(self, name):
        listed = self.git("for-each-ref", "--format=%(refname)", f"refs/heads/{name}", f"refs/remotes/*/{name}")
        return bool(listed)

    def branch(self):
        name = self.checked_out or self.git("branch", "--show-current")
        if not name:
            raise Unclear("the current branch is not known")
        return name

    def push_target(self):
        """The remote branch a push without a refspec updates."""
        name = self.branch()
        ref = self.git("for-each-ref", "--format=%(push:lstrip=3)", f"refs/heads/{name}")
        return ref or name

    def push_remote(self):
        name = self.checked_out or self.git("branch", "--show-current")
        named = self.git("for-each-ref", "--format=%(push:remotename)", f"refs/heads/{name}") if name else ""
        return named or "origin"

    def url(self, remote):
        return remote if re.search(r"[:/]", remote) else self.git("remote", "get-url", "--push", remote)

    def is_local(self, remote):
        """Whether the remote is a folder on this machine, as in a throwaway test repo."""
        return self.url(remote).startswith(("/", "./", "../", "file://"))

    def slug(self, remote):
        """<owner>/<repo> of a GitHub remote (name or URL), or an empty string."""
        url = self.url(remote)
        match = re.search(r"github\.com[^:/]*(?::\d+)?[:/]([^/]+/[^/]+?)(?:\.git)?/?$", url)
        return match[1] if match else ""

    def default_branch(self, remote):
        return self.git("symbolic-ref", "--short", f"refs/remotes/{remote}/HEAD").removeprefix(f"{remote}/")


def github(path, query):
    """GET one GitHub API path. Returns None when the branch does not exist yet."""
    code, out, error = run(["gh", "api", path, "--jq", query])
    if code == 0:
        return out
    if "Branch not found" in error:
        return None
    raise Unknown("GitHub did not say whether the branch is protected")


def guard_reason(repo, remote, branch):
    """Why a push to this branch needs approval, or an empty string."""
    if repo.is_local(remote):
        return ""
    if branch in DEFAULT_NAMES or branch == repo.default_branch(remote):
        return f"`{branch}` is the default branch"
    slug = repo.slug(remote)
    if not slug:
        raise Unknown(f"the remote `{remote}` is not a GitHub repository, so its branch protection is not known")
    if branch == github(f"repos/{slug}", ".default_branch"):
        return f"`{branch}` is the default branch of {slug}"
    ref = quote(branch, safe="")
    if github(f"repos/{slug}/branches/{ref}", ".protection.enabled") == "true":
        return f"`{branch}` is a protected branch of {slug}"
    rules = github(f"repos/{slug}/rules/branches/{ref}", '[.[].type] | join(" ")') or ""
    if GUARD_RULES & set(rules.split()):
        return f"a ruleset of {slug} guards `{branch}`"
    return ""


def parse_push(args):
    """Split the words after `git push` into (flags, positional arguments)."""
    flags, positional, words = [], [], iter(args)
    for word in words:
        if word in PUSH_VALUE_OPTIONS:
            value = next(words, "")
            if word == "--repo":
                flags.append(f"--repo={value}")
        elif word.startswith("-"):
            flags.append(word)
        else:
            positional.append(word)
    return flags, positional


def push_reason(repo, args):
    """Why this push needs approval, or an empty string."""
    flags, positional = parse_push(args)
    if {"-n", "--dry-run"} & set(flags):
        return ""
    if {"--all", "--branches", "--mirror"} & set(flags):
        return "it pushes every branch"
    named = next((flag[len("--repo="):] for flag in flags if flag.startswith("--repo=")), "")
    remote = positional[0] if positional else named or repo.push_remote()
    refspecs = positional[1:]
    if not refspecs:
        return guard_reason(repo, remote, repo.push_target())
    if refspecs[0] == "tag":
        return ""
    for refspec in refspecs:
        source, colon, target = refspec.removeprefix("+").partition(":")
        target = target if colon else source
        if not target or "*" in target:
            return "it pushes every matching branch"
        if target.startswith("refs/tags/"):
            continue
        target = target.removeprefix("refs/heads/")
        reason = guard_reason(repo, remote, repo.branch() if target in {"HEAD", "@"} else target)
        if reason:
            return reason
    return ""


def checkout_branch(repo, subcommand, args):
    """The branch `git checkout` or `git switch` moves to, or None when it stays."""
    if "--" in args:
        return None
    for index, word in enumerate(args[:-1]):
        if word in {"-b", "-B", "-c", "-C", "--create", "--force-create", "--orphan"}:
            return args[index + 1]
    names = [word for word in args if not word.startswith("-")]
    if names and (subcommand == "switch" or repo.has_branch(names[0])):
        return names[0]
    return None


def new_worktree(repo, args):
    """(folder, branch) that `git worktree add` creates, or None when that is not clear."""
    if None in args or args[:1] != ["add"]:
        return None
    branch, positional, words = "", [], iter(args[1:])
    for word in words:
        if word in {"-b", "-B"}:
            branch = next(words, "")
        elif word == "--reason":
            next(words, "")
        elif not word.startswith("-"):
            positional.append(word)
    if not positional:
        return None
    if not branch and len(positional) > 1 and not repo.has_branch(positional[1]):
        return None  # a commit without a branch
    named = positional[1] if len(positional) > 1 else os.path.basename(positional[0].rstrip("/"))
    return os.path.join(repo.path, positional[0]), branch or named


def check(command, cwd):
    """Walk through the command and return the first reason to ask, or an empty string."""
    repos = {}  # folder -> Repo, where an earlier part of the command changes the branch or adds a worktree

    for where, name, args in commands_in(command, cwd):
        if name != "git":
            continue
        while args and args[0] is not None and args[0].startswith("-"):
            option, args = args[0], args[1:]
            if option in GIT_VALUE_OPTIONS:
                if option == "-C":
                    where = os.path.join(where or "", args[0]) if args and args[0] else None
                args = args[1:]
        if not args or args[0] not in {"push", "checkout", "switch", "worktree"}:
            continue
        subcommand, args = args[0], args[1:]
        folder = os.path.realpath(where) if where else ""
        repo = repos.get(folder) or (Repo(folder) if os.path.isdir(folder) else None)
        if subcommand == "push":
            if None in args:
                raise Unclear("it uses a variable or a command whose value is not known")
            if not repo:
                raise Unclear("the folder it runs in is not known, or does not exist yet")
            reason = push_reason(repo, args)
            if reason:
                return reason
        elif repo and subcommand == "worktree":
            created = new_worktree(repo, args)
            if created:
                repos[os.path.realpath(created[0])] = Repo(repo.path, created[1])
        elif repo and None not in args:
            moved = checkout_branch(repo, subcommand, args)
            if moved:
                repos[folder] = Repo(repo.path, moved)
    return ""


def decide(command, cwd):
    """The (decision, reason) for this command, or None when it may run."""
    try:
        reason = check(command, cwd)
    except Unknown as unknown:
        reason = f"push-gate cannot tell if the branch is protected: {unknown}"
    except (Unclear, ValueError) as unclear:
        return "deny", (
            f"push-gate cannot tell where this git push goes: {unclear}. Nothing ran. Do not ask the user. Run "
            "the steps before the push first, then the push as its own command with everything written out: "
            "git -C /full/path/of/the/worktree push -u origin <branch>. If the command does not push and only "
            "contains that text, write the text with the Write tool."
        )
    return ("ask", f"This git push needs your approval: {reason}.") if reason else None


def main():
    event = json.load(sys.stdin)
    command = (event.get("tool_input") or {}).get("command") or ""
    if not re.search(r"\bgit\b[\s\S]*\bpush\b", command):
        return
    decision = decide(command, event.get("cwd") or os.getcwd())
    if decision:
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": decision[0],
            "permissionDecisionReason": decision[1],
        }}))


if __name__ == "__main__":
    main()
