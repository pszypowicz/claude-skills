"""Offline tests for the bundled scripts, against an upstream and a fork built on disk."""

import os
import shutil
import subprocess
import tempfile
import unittest

PLUGIN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = os.path.join(PLUGIN, "skills", "fork-rebase", "scripts")
TRIAGE = os.path.join(SCRIPTS, "triage.sh")
EACH_COMMIT = os.path.join(SCRIPTS, "each-commit.sh")
GIT_ENV = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
               GIT_AUTHOR_NAME="Test", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_NAME="Test", GIT_COMMITTER_EMAIL="test@example.invalid")


def run(*args, cwd=None):
    return subprocess.run(list(args), capture_output=True, text=True, env=GIT_ENV, cwd=cwd)


class ForkRepo(unittest.TestCase):
    """v1 -> (upstream: touch x, take P2's change, tag v2) and fork on v1: P1..P4."""

    def setUp(self):
        self.repo = tempfile.mkdtemp(prefix="fork-rebase-test-")
        self.addCleanup(shutil.rmtree, self.repo, ignore_errors=True)
        self.git("init", "-q", "-b", "main")
        self.write("x", "one\ntwo\nthree\n")
        self.write("y", "y\n")
        self.write("z", "z\n")
        self.commit("base")
        self.git("tag", "-a", "v1", "-m", "v1")

        self.write("x", "one\nTWO upstream\nthree\n")
        self.commit("upstream changes x")
        self.write("z", "z\nshared fix\n")
        self.commit("upstream takes the shared fix")
        self.git("tag", "-a", "v2", "-m", "v2")

        self.git("switch", "-q", "-c", "fork", "v1")
        self.write("y", "y\nfork feature\n")
        self.p1 = self.commit("P1 fork feature")
        self.write("z", "z\nshared fix\n")
        self.p2 = self.commit("P2 shared fix")
        self.write("x", "one\nTWO fork\nthree\n")
        self.p3 = self.commit("P3 fork changes x")
        self.write("w", "w\n")
        self.p4 = self.commit("P4 adds w")

    def git(self, *args):
        result = run("git", "-C", self.repo, *args)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def write(self, name, text):
        with open(os.path.join(self.repo, name), "w") as f:
            f.write(text)

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)
        return self.git("rev-parse", "--short", "HEAD")


class TestTriage(ForkRepo):
    def test_reports_replay_and_patch_identity(self):
        head = self.git("rev-parse", "fork")
        result = run("bash", TRIAGE, "--repo", self.repo, "--branch", "fork", "--target", "v2")
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = result.stdout.splitlines()
        self.assertIn("anchor  " + self.git("rev-parse", "--short", "v1^{commit}") + "  v1", lines)
        self.assertIn("stack   4 commits, 0 merges", lines)
        self.assertIn(f"{self.p1}  applies  -  P1 fork feature", lines)
        self.assertIn(f"{self.p2}  empty  same  P2 shared fix", lines)
        self.assertIn(f"{self.p3}  conflicts:x  -  P3 fork changes x", lines)
        self.assertIn(f"{self.p4}  alone-applies  -  P4 adds w", lines)
        # The branch and the worktree list are unchanged.
        self.assertEqual(self.git("rev-parse", "fork"), head)
        self.assertEqual(len(self.git("worktree", "list").splitlines()), 1)

    def test_lists_upstream_commits_on_the_same_files(self):
        result = run("bash", TRIAGE, "--repo", self.repo, "--branch", "fork", "--target", "v2")
        out = result.stdout
        overlap = out[out.index("Upstream commits that touch the same files:"):]
        p3_block = overlap[overlap.index(f"{self.p3} P3"):overlap.index(f"{self.p4} P4")]
        self.assertIn("upstream changes x", p3_block)
        p4_block = overlap[overlap.index(f"{self.p4} P4"):]
        self.assertIn("none", p4_block)

    def test_reports_an_untagged_anchor(self):
        self.git("tag", "-d", "v1")
        result = run("bash", TRIAGE, "--repo", self.repo, "--branch", "fork", "--target", "v2")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertRegex(result.stdout, r"(?m)^anchor  \w+  untagged$")

    def test_requires_branch_and_target(self):
        result = run("bash", TRIAGE, "--repo", self.repo, "--branch", "fork")
        self.assertEqual(result.returncode, 2)
        self.assertIn("--branch and --target are required", result.stderr)

    def test_rejects_an_unknown_ref(self):
        result = run("bash", TRIAGE, "--repo", self.repo, "--branch", "fork", "--target", "v9")
        self.assertEqual(result.returncode, 2)
        self.assertIn("not a commit: v9", result.stderr)

    def test_help(self):
        result = run("bash", TRIAGE, "--help")
        self.assertEqual(result.returncode, 0)
        self.assertIn("Usage:", result.stdout)


class TestEachCommit(ForkRepo):
    def test_passes_every_commit(self):
        result = run("bash", EACH_COMMIT, "--repo", self.repo, "--from", "v1", "--to", "fork",
                     "--command", "test -f y")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        passes = [line for line in result.stdout.splitlines() if line.startswith("PASS ")]
        self.assertEqual([line.split()[1] for line in passes], [self.p1, self.p2, self.p3, self.p4])
        self.assertEqual(len(self.git("worktree", "list").splitlines()), 1)

    def test_stops_at_the_first_failure(self):
        result = run("bash", EACH_COMMIT, "--repo", self.repo, "--from", "v1", "--to", "fork",
                     "--command", "grep -q 'shared fix' z")
        self.assertEqual(result.returncode, 1)
        lines = result.stdout.splitlines()
        self.assertTrue(lines[0].startswith(f"FAIL {self.p1} "), lines)
        self.assertFalse(any(line.startswith(("PASS", "FAIL")) for line in lines[1:]), lines)

    def test_keep_going_runs_every_commit(self):
        result = run("bash", EACH_COMMIT, "--repo", self.repo, "--from", "v1", "--to", "fork",
                     "--command", "grep -q 'shared fix' z", "--keep-going")
        self.assertEqual(result.returncode, 1)
        verdicts = [line.split()[0] for line in result.stdout.splitlines() if line.startswith(("PASS", "FAIL"))]
        self.assertEqual(verdicts, ["FAIL", "PASS", "PASS", "PASS"])

    def test_keeps_logs_in_the_given_directory(self):
        logs = os.path.join(self.repo, "..", os.path.basename(self.repo) + "-logs")
        self.addCleanup(shutil.rmtree, logs, ignore_errors=True)
        result = run("bash", EACH_COMMIT, "--repo", self.repo, "--from", "v1", "--to", "fork",
                     "--command", "echo built", "--log-dir", logs)
        self.assertEqual(result.returncode, 0, result.stderr)
        with open(os.path.join(logs, f"{self.p4}.log")) as f:
            self.assertEqual(f.read(), "built\n")

    def test_requires_a_command(self):
        result = run("bash", EACH_COMMIT, "--repo", self.repo, "--from", "v1", "--to", "fork")
        self.assertEqual(result.returncode, 2)
        self.assertIn("--from, --to and --command are required", result.stderr)


if __name__ == "__main__":
    unittest.main()
