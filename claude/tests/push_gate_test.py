#!/usr/bin/env python3
"""Tests for claude/hooks/push-gate.py. Run: python3 claude/tests/push_gate_test.py

Each test runs the hook as Claude Code does, in a throwaway repo, with a fake `gh` on PATH.
"""

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

HOOK = Path(__file__).resolve().parents[1] / "hooks" / "push-gate.py"
FAKE_GH = """#!/bin/sh
[ -n "$GH_DOWN" ] && { echo "network down" >&2; exit 1; }
case "$2" in
  */rules/branches/ruled) echo "required_signatures pull_request" ;;
  */rules/branches/*) echo "required_signatures" ;;
  */branches/classic) echo true ;;
  */branches/brand-new) echo "gh: Branch not found (HTTP 404)" >&2; exit 1 ;;
  */branches/*) echo false ;;
  repos/acme/shop) echo develop ;;
  *) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
esac
"""


class PushGateTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(os.path.realpath(self.temp.name))
        self.repo, self.other = root / "shop", root / "elsewhere"
        self.other.mkdir()
        (root / "bin").mkdir()
        (root / "bin" / "gh").write_text(FAKE_GH)
        (root / "bin" / "gh").chmod(0o755)
        self.env = {**os.environ, "PATH": f"{root}/bin:{os.environ['PATH']}", "GIT_CONFIG_GLOBAL": "/dev/null",
                    "GIT_CONFIG_SYSTEM": "/dev/null"}
        self.git("init", "-q", "-b", "main", str(self.repo), cwd=root)
        self.git("remote", "add", "origin", "git@github.com:acme/shop.git")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "--allow-empty", "-m", "x")
        self.git("checkout", "-q", "-b", "feature")

    def git(self, *args, cwd=None):
        subprocess.run(["git", *args], cwd=cwd or self.repo, env=self.env, check=True)

    def reason(self, command, cwd=None, decision="ask", **env):
        event = json.dumps({"tool_input": {"command": command}, "cwd": str(cwd or self.repo)})
        done = subprocess.run(["python3", "-I", str(HOOK)], input=event, capture_output=True, text=True,
                              env={**self.env, **env})
        self.assertEqual((done.returncode, done.stderr), (0, ""), command)
        if not done.stdout:
            return ""
        output = json.loads(done.stdout)["hookSpecificOutput"]
        self.assertEqual(output["permissionDecision"], decision, output)
        return output["permissionDecisionReason"]

    def asks(self, *commands, because="", **options):
        for command in commands:
            with self.subTest(command):
                self.assertIn(because or "needs your approval", self.reason(command, **options))

    def denies(self, *commands, **options):
        """The agent has to write the push out. The user is not asked."""
        self.asks(*commands, because="cannot tell where", decision="deny", **options)

    def allows(self, *commands, **options):
        for command in commands:
            with self.subTest(command):
                self.assertEqual(self.reason(command, **options), "")

    def test_default_branch(self):
        self.asks("git push origin main", "git push origin HEAD:main", "git push origin +feature:refs/heads/main",
                  "git push origin :main", "git push --delete origin main", "git push -u origin feature main",
                  "git status && git push origin main 2>&1 | tail -3", "GIT_TRACE=1 git push origin 'main'",
                  "git -c push.default=current push origin main", "if git push origin main; then echo ok; fi",
                  "(git push origin main)", "git add .\ngit push \\\n  origin main", "git push origin develop",
                  "/usr/bin/git push https://github.com/acme/shop.git main", because="is the default branch")

    def test_guarded_branches(self):
        self.asks("git push origin classic", because="protected branch")
        self.asks("git push origin ruled", because="ruleset")

    def test_ordinary_branches(self):
        self.allows("git push", "git push -u origin feature", "git push origin HEAD", "git push origin brand-new",
                    'git push -u origin "$(git branch --show-current)"', "git push origin main:feature",
                    'B=feature; git push origin "$B"', "git push --force-with-lease origin feature 2>&1",
                    "git push -o ci.skip origin feature", "git push origin refs/tags/v1", "git push --dry-run origin main")

    def test_push_without_refspec_follows_the_branch(self):
        self.git("checkout", "-q", "main")
        self.asks("git push", "git push origin", "git push origin HEAD", because="is the default branch")

    def test_upstream_named_main(self):
        self.git("config", "push.default", "upstream")
        self.git("config", "branch.feature.remote", "origin")
        self.git("config", "branch.feature.merge", "refs/heads/main")
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        self.asks("git push", because="is the default branch")

    def test_checkout_earlier_in_the_command(self):
        self.asks("git checkout main && git merge feature && git push", "git switch main; git push origin HEAD",
                  because="is the default branch")
        self.git("checkout", "-q", "main")
        self.allows("git checkout -b topic && git push -u origin HEAD", "git switch -c topic && git push")
        self.asks("git checkout README.md && git push", "git checkout -- feature && git push",
                  because="is the default branch")

    def test_directory(self):
        self.asks(f"cd {self.repo} && git push origin main", f"git -C {self.repo} push origin main",
                  because="is the default branch", cwd=self.other)
        self.allows(f'W="{self.repo}"; cd "$W" && git push', f"git -C '{self.repo}' push", cwd=self.other)
        self.allows('cd "${ROOT%/}/shop" && git push', cwd=self.other, ROOT=f"{self.repo.parent}/")
        self.allows('cd "${ROOT:-/tmp}/shop" && git push', f'cd "${{NOT_SET:-{self.repo.parent}}}/shop" && git push',
                    cwd=self.other, ROOT=str(self.repo.parent))

    def test_commit_trailer_and_redirects(self):
        commit = 'git commit -qm "fix: x\n\nCo-Authored-By: Claude <noreply@anthropic.com>" && '
        self.allows(commit + "git push 2>&1 | tail -1", "git push -q origin feature 2>&1 | grep -v '^remote:'",
                    "git push > /dev/null 2>&1; git status", 'git push &> "/tmp/a log"')
        self.asks(commit + "git push origin main 2>&1 | tail -1", "git push origin main > /dev/null",
                  "git push 2>/dev/null origin main", because="is the default branch")

    def test_exported_folder(self):
        self.allows(f'export W="{self.repo}" S=/tmp; cd $W; git push', f"export W={self.repo}\ngit -C $W push", cwd=self.other)
        self.asks(f"export W={self.repo} B=main; cd $W; git push origin $B", because="is the default branch", cwd=self.other)

    def test_subshell(self):
        self.allows(f"( cd {self.other}; ls ); git push", f"(cd {self.repo}; git push)", "(cd /no/such/dir; ls); git push")
        self.git("checkout", "-q", "main")
        self.asks(f"(cd {self.other} && ls) && git push", 'OUT="$(git push origin main 2>&1)"; echo "$OUT"',
                  because="is the default branch")

    def test_worktree_made_in_the_same_command(self):
        tree = self.other / "tree"
        self.allows(f"git worktree add -q -b topic {tree} HEAD; cd {tree}; git push -u origin topic",
                    f"git worktree add -q --no-track -b topic {tree} main && cd {tree} && git push",
                    f"git worktree add {tree} && git -C {tree} push")
        self.asks(f"git worktree add {tree} main && cd {tree} && git push", because="is the default branch")
        self.denies(f"git worktree add --detach {tree} HEAD~0 && cd {tree} && git push")

    def test_remote_on_this_machine(self):
        self.git("init", "-q", "--bare", str(self.other / "o.git"))
        self.git("remote", "set-url", "origin", str(self.other / "o.git"))
        self.allows("git push origin main", "git push -qf origin feature:main", "git push ../elsewhere/o.git main")
        self.asks("git push git@github.com:acme/shop.git main", because="is the default branch")

    def test_unclear_command_goes_back_to_the_agent(self):
        self.denies('git push origin "$(cat branch)"', "git push origin $UNSET_NAME", 'cd "$(mktemp -d)" && git push',
                    "cd /no/such/dir && git push", "git push 'origin", "for r in a b; do cd $r && git push; done",
                    "p() { cd /srv/$1 && git push; }; p shop")

    def test_unknown_protection_asks(self):
        self.asks("git push origin feature", because="cannot tell", GH_DOWN="1")
        self.asks("git push https://gitlab.com/acme/shop.git feature", because="cannot tell")

    def test_every_branch(self):
        self.asks("git push --all", "git push --mirror origin", "git push origin :", because="every")

    def test_not_a_push(self):
        self.allows("git status", "echo 'git push origin main'", "git stash push -m main", "git log --grep push main",
                    "git commit -m 'git push origin main'", "# git push origin main\ngit status",
                    "cat > notes.md <<'E'\nDon't run git push origin main\ngit push origin main\nE\ngit status")


if __name__ == "__main__":
    unittest.main()
