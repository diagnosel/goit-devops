"""Use disposable local repositories to check main updates and conflict handling."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

CI = Path(__file__).resolve().parents[1] / "ci"


class PushValuesTests(unittest.TestCase):
    def git(self, directory, *args):
        return subprocess.run(["git", "-C", str(directory), *args], check=True, capture_output=True, text=True).stdout.strip()

    def test_git_can_execute_the_configured_askpass_helper(self):
        setup = next(line for line in (CI / "push_values.sh").read_text().splitlines()
                     if line.startswith("export GIT_ASKPASS="))
        with tempfile.TemporaryDirectory() as workspace:
            shutil.copytree(CI, Path(workspace) / "final-project/ci")
            env = {**os.environ, "WORKSPACE": workspace,
                   "GITOPS_USER": "course-test", "GITOPS_TOKEN": "fake-course-token",
                   "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_NOSYSTEM": "1",
                   "GIT_CONFIG_GLOBAL": os.devnull}
            result = subprocess.run(
                ["sh", "-c", setup + '\ngit -c credential.helper= credential fill'],
                input="protocol=https\nhost=github.com\n\n", env=env,
                capture_output=True, text=True,
            )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("username=course-test", result.stdout)
        self.assertIn("password=fake-course-token", result.stdout)

    def test_push_updates_main_and_second_identical_run_has_no_commit(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            remote = root / "remote.git"
            remote.mkdir()
            self.git(remote, "init", "--bare", "--initial-branch=main")
            workspace = root / "workspace"
            workspace.mkdir()
            checkout = workspace / "gitops"
            self.git(workspace, "clone", str(remote), str(checkout))
            self.git(checkout, "config", "user.name", "Course Test")
            self.git(checkout, "config", "user.email", "test@example.invalid")
            values = checkout / "charts/django-app/values.yaml"
            values.parent.mkdir(parents=True)
            values.write_text("image:\n  tag: bootstrap\n")
            self.git(checkout, "add", ".")
            self.git(checkout, "commit", "-m", "Initial chart")
            self.git(checkout, "push", "origin", "main")
            helper = workspace / "final-project/ci"
            shutil.copytree(CI, helper)
            values.write_text("image:\n  tag: 17-aabbccddeeff\n")
            env = {**os.environ, "WORKSPACE": str(workspace), "IMAGE_TAG": "17-aabbccddeeff"}
            for _ in range(2):
                result = subprocess.run(["sh", str(helper / "push_values.sh")], env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(self.git(remote, "rev-list", "--count", "main"), "2")
            self.assertEqual(self.git(remote, "show", "main:charts/django-app/values.yaml"), "image:\n  tag: 17-aabbccddeeff")

            # Another writer advances main after this workspace cloned it.
            second = root / "second"
            self.git(root, "clone", str(remote), str(second))
            self.git(second, "config", "user.name", "Course Test")
            self.git(second, "config", "user.email", "test@example.invalid")
            (second / "README.md").write_text("Another writer\n")
            self.git(second, "add", ".")
            self.git(second, "commit", "-m", "Another writer")
            self.git(second, "push", "origin", "main")
            remote_head = self.git(remote, "rev-parse", "main")
            values.write_text("image:\n  tag: 18-aabbccddeeff\n")
            result = subprocess.run(["sh", str(helper / "push_values.sh")], env=env, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(self.git(remote, "rev-parse", "main"), remote_head)


if __name__ == "__main__":
    unittest.main()
