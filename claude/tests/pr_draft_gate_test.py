#!/usr/bin/env python3
"""Tests for claude/hooks/pr-draft-gate.sh. Run: python3 claude/tests/pr_draft_gate_test.py

Each test runs the hook as Claude Code does, with a main checkout without a marker, a worktree whose
commit has one, and a fake `gh` on PATH.
"""

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

HOOK = Path(__file__).resolve().parents[1] / "hooks" / "pr-draft-gate.sh"
FAKE_GH = """#!/bin/sh
case "$1 $2" in
  "repo view") git rev-parse --git-dir >/dev/null 2>&1 && echo Acme/shop ;;
  "pr view") printf '%s\\thttps://github.com/Acme/shop/pull/7\\n' "$PR_HEAD" ;;
esac
"""
CREATE = 'gh pr create --title "feat: x (y); z" --body-file /tmp/b.md'


class PrDraftGateTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(os.path.realpath(temp.name))
        self.main, self.tree, self.markers = self.root / "shop", self.root / "trees" / "topic", self.root / "markers"
        (self.root / "bin").mkdir()
        self.markers.mkdir()
        (self.root / "bin" / "gh").write_text(FAKE_GH)
        (self.root / "bin" / "gh").chmod(0o755)
        self.env = {**os.environ, "PATH": f"{self.root}/bin:{os.environ['PATH']}", "GIT_CONFIG_GLOBAL": "/dev/null",
                    "GIT_CONFIG_SYSTEM": "/dev/null", "PR_SELF_REVIEW_DIR": str(self.markers), "TREES": f"{self.root}/trees/"}
        self.git(self.root, "init", "-q", "-b", "main", str(self.main))
        self.commit(self.main)
        self.git(self.main, "worktree", "add", "-q", "-b", "me/topic", str(self.tree))
        self.head = self.commit(self.tree)
        (self.markers / f"acme-shop-{self.head}").touch()

    def git(self, where, *args):
        return subprocess.run(["git", *args], cwd=where, env=self.env, check=True, capture_output=True, text=True).stdout.strip()

    def commit(self, where):
        self.git(where, "-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "--allow-empty", "-m", "x")
        return self.git(where, "rev-parse", "HEAD")

    def reason(self, command, cwd=None, **env):
        event = json.dumps({"tool_input": {"command": command}, "cwd": str(cwd or self.main)})
        done = subprocess.run(["bash", str(HOOK)], input=event, capture_output=True, text=True, env={**self.env, **env})
        self.assertEqual((done.returncode, done.stderr), (0, ""), command)
        if not done.stdout:
            return ""
        output = json.loads(done.stdout)["hookSpecificOutput"]
        self.assertEqual(output["permissionDecision"], "deny")
        return output["permissionDecisionReason"]

    def denies(self, *commands, because, **options):
        for command in commands:
            with self.subTest(command):
                self.assertIn(because, self.reason(command, **options))

    def allows(self, *commands, **options):
        for command in commands:
            with self.subTest(command):
                self.assertEqual(self.reason(command, **options), "")

    def test_reviewed_worktree(self):
        self.allows(f"cd {self.tree} && {CREATE}", f"cd {self.tree}\ncat > b.md <<'E'\nIt's `x`\nE\n{CREATE}",
                    f'W={self.tree}; cd $W && {CREATE}', f'export W={self.tree}; cd "$W"; {CREATE}',
                    f'cd "${{TREES%/}}/topic" && {CREATE}', f'cd "${{TREES:-/tmp}}/topic" && {CREATE} -R Acme/shop',
                    f'cd {self.tree}; (cd /tmp; ls); URL="$({CREATE})"; echo "$URL"', f"cd {self.tree}; N=$({CREATE})")

    def test_head_names_the_commit(self):
        self.allows(f"{CREATE} -R Acme/shop --head me/topic", f"{CREATE} --head=me/topic", f"{CREATE} -H me:me/topic")
        self.denies(f"cd {self.tree} && {CREATE} --head main", because="refs/heads/main")
        self.denies(f"{CREATE} --head nope", because="could not read the commit")

    def test_commit_without_marker(self):
        self.denies(CREATE, f"git status; {CREATE} 2>&1 | tail -1", f'URL="$({CREATE})"', f"(cd {self.tree}); {CREATE}",
                    f"{CREATE} --body 'not a --draft'", because="no review marker")
        self.commit(self.tree)
        self.denies(f"cd {self.tree} && {CREATE}", because="no review marker")

    def test_unknown_folder(self):
        self.denies(f'cd "$(cat path)" && {CREATE}', f"cd $NOT_SET && {CREATE}", f"cd /no/such/dir && {CREATE}",
                    because="which folder")
        self.denies(f"{CREATE} -R Acme/shop", because="could not read the commit", cwd=self.root)
        self.denies(f"{CREATE} 'open quote", because="could not read this command")

    def test_drafts(self):
        self.allows(f"{CREATE} --draft", f"{CREATE} -d", f"{CREATE} --draft=true")

    def test_only_text(self):
        self.allows(f"cat > SKILL.md <<'MD'\nDon't guess. Run:\n{CREATE}\nMD\nls", f"git commit -m 'docs: x; {CREATE[:12]}'",
                    "echo 'gh pr ready'", "echo it's about gh pr create", "# gh pr create\nls", "gh pr view 7", "gh pr list")

    def test_ready(self):
        self.allows("gh pr ready 7 -R Acme/shop", "gh pr ready", PR_HEAD=self.head)
        self.allows("gh pr ready 7 --undo", PR_HEAD="0" * 40)
        self.denies("gh pr ready 7 -R Acme/shop", "gh pr ready", because="no review marker", PR_HEAD="0" * 40)


if __name__ == "__main__":
    unittest.main()
