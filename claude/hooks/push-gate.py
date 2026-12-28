#!/usr/bin/env python3
"""Claude Code PreToolUse hook (Bash): ask before a `git push` to the default or a guarded branch.

Guarded means that GitHub restricts direct pushes to it: classic branch protection, or a ruleset that
requires a pull request, status checks or a merge queue. A ruleset that only wants signed commits does
not count, because it covers every branch of an organization.

Reads the hook JSON on stdin. Prints an "ask" decision when the push needs the user's approval or when
its target is unclear; prints nothing otherwise. A safety net, not a sandbox: it does not see a push
inside a script, an alias, `bash -c` or `eval`.
"""

import json
import os
import re
import shlex
import subprocess
import sys
from urllib.parse import quote

DEFAULT_NAMES = {"main", "master"}
GUARD_RULES = {"pull_request", "required_status_checks", "merge_queue", "required_deployments", "update"}
PREFIX_WORDS = {"if", "then", "else", "elif", "do", "while", "until", "!", "{", "time", "command", "env", "exec", "nohup"}
GIT_VALUE_OPTIONS = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--config-env"}
PUSH_VALUE_OPTIONS = {"-o", "--push-option", "--repo", "--receive-pack", "--exec"}
CURRENT_BRANCH = re.compile(
    r"\$\(\s*git (?:branch --show-current|rev-parse --abbrev-ref HEAD|symbolic-ref --short HEAD)\s*\)"
)
HEREDOC = re.compile(r"<<-?[ \t]*(['\"]?)(\w+)\1([^\n]*)\n(?:.*?\n)??[ \t]*\2(?=\n|\)|$)", re.S)
ASSIGNMENT = re.compile(r"^([A-Za-z_]\w*)=(.*)$", re.S)
VARIABLE = re.compile(r"\$(?:(\w+)|\{(\w+)(%/|:-[^${}]*)?\})")
SEPARATORS = ";&|()\n"
REDIRECTS = "<>"


class Unclear(Exception):
    """The push target cannot be worked out from the command."""


def run(args, cwd=None, timeout=6):
    """Run a command. Returns (exit code, stdout, stderr); a failed start or a timeout is code 1."""
    try:
        done = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=timeout)
        return done.returncode, done.stdout.strip(), done.stderr.strip()
    except (OSError, subprocess.TimeoutExpired) as error:
        return 1, "", str(error)


def split_commands(text):
    """Split shell text into simple commands, each a list of words. Raises ValueError on bad quoting."""
    text = HEREDOC.sub(r"\3", text.replace("\\\n", " "))
    text = re.sub(r"(?m)^[ \t]*#.*$", "", text)
    text = CURRENT_BRANCH.sub("HEAD", text)
    lexer = shlex.shlex(text, posix=True, punctuation_chars=SEPARATORS + REDIRECTS)
    lexer.whitespace, lexer.commenters, lexer.whitespace_split = " \t\r", "", True
    commands, words, redirected = [], [], False
    for token in lexer:
        operator = bool(token) and all(char in SEPARATORS + REDIRECTS for char in token)
        if redirected and not operator:
            redirected = False  # the file or descriptor of a redirect is not an argument
        elif operator and set(token) & set(REDIRECTS) and "(" not in token:
            redirected = True
            if words and words[-1].isdigit():
                words.pop()  # the 2 of 2>&1
        elif operator:
            redirected = False
            commands.append(words)
            words = []
        else:
            words.append(token)
    commands.append(words)
    return [words for words in commands if words]


def expand(word, variables):
    """Expand simple variables and a leading ~. Returns None when the value is not known."""
    def value(match):
        name, modifier = match[1] or match[2], match[3] or ""
        if modifier.startswith(":-"):
            return variables.get(name) or modifier[2:]
        return variables[name].removesuffix("/") if modifier else variables[name]

    try:
        word = VARIABLE.sub(value, word)
    except KeyError:
        return None
    if "$" in word or "`" in word:
        return None
    return os.path.expanduser(word)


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

    def slug(self, remote):
        """<owner>/<repo> of a GitHub remote (name or URL), or an empty string."""
        url = remote if re.search(r"[:/]", remote) else self.git("remote", "get-url", "--push", remote)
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
    raise Unclear("GitHub did not say whether the branch is protected")


def guard_reason(repo, remote, branch):
    """Why a push to this branch needs approval, or an empty string."""
    if branch in DEFAULT_NAMES or branch == repo.default_branch(remote):
        return f"`{branch}` is the default branch"
    slug = repo.slug(remote)
    if not slug:
        raise Unclear(f"the remote `{remote}` is not a GitHub repository, so its branch protection is not known")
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


def check(command, cwd):
    """Walk through the command and return the first reason to ask, or an empty string."""
    variables, path, branches = dict(os.environ), cwd, {}
    try:
        commands = split_commands(command)
    except ValueError as error:
        raise Unclear("the command could not be parsed") from error

    for words in commands:
        while words and (words[0] in PREFIX_WORDS or ASSIGNMENT.match(words[0])):
            assigned = ASSIGNMENT.match(words[0])
            if assigned:
                value = expand(assigned[2], variables)
                variables.pop(assigned[1], None)
                if value is not None:
                    variables[assigned[1]] = value
            words = words[1:]
        if not words:
            continue
        name, args = words[0], [expand(word, variables) for word in words[1:]]
        if name == "cd":
            target = args[0] if args else os.path.expanduser("~")
            path = os.path.join(path, target) if path and target else target if target and os.path.isabs(target) else None
        if name.rsplit("/", 1)[-1] != "git":
            continue

        where = path
        while args and args[0] is not None and args[0].startswith("-"):
            option, args = args[0], args[1:]
            if option in GIT_VALUE_OPTIONS:
                if option == "-C":
                    where = os.path.join(where or "", args[0]) if args and args[0] else None
                args = args[1:]
        if not args or args[0] not in {"push", "checkout", "switch"}:
            continue
        subcommand, args = args[0], args[1:]
        if subcommand != "push":
            if where and None not in args:
                moved = checkout_branch(Repo(where), subcommand, args)
                if moved:
                    branches[os.path.realpath(where)] = moved
            continue
        if None in args:
            raise Unclear("it uses a variable or a command whose value is not known")
        if not where or not os.path.isdir(where):
            raise Unclear("the directory it runs in is not known")
        reason = push_reason(Repo(where, branches.get(os.path.realpath(where))), args)
        if reason:
            return reason
    return ""


def main():
    event = json.load(sys.stdin)
    command = (event.get("tool_input") or {}).get("command") or ""
    if not re.search(r"\bgit\b[\s\S]*\bpush\b", command):
        return
    try:
        reason = check(command, event.get("cwd") or os.getcwd())
    except Unclear as unclear:
        reason = f"push-gate cannot tell where it goes: {unclear}"
    if reason:
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "ask",
            "permissionDecisionReason": f"This git push needs your approval: {reason}.",
        }}))


if __name__ == "__main__":
    main()
