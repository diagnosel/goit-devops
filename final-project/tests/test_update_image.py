"""Exercise the same values update that Jenkins runs, without network access."""
from pathlib import Path
import subprocess
import tempfile
import unittest

import yaml

SCRIPT = Path(__file__).resolve().parents[1] / "ci" / "update_image.py"
REPOSITORY = "123456789012.dkr.ecr.eu-north-1.amazonaws.com/final-project-django"


class UpdateImageTests(unittest.TestCase):
    def update(self, content, repository=REPOSITORY, tag="17-aabbccddeeff"):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "values.yaml"
            path.write_text(content)
            result = subprocess.run(
                ["python3", str(SCRIPT), str(path), repository, tag],
                capture_output=True, text=True,
            )
            return result, path.read_text()

    def test_updates_only_image_and_preserves_other_settings(self):
        result, content = self.update("image:\n  repository: old\n  tag: bootstrap\n  pullPolicy: IfNotPresent\nexistingSecret: django-app-secrets\nreplicaCount: 2\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(yaml.safe_load(content), {
            "image": {"repository": REPOSITORY, "tag": "17-aabbccddeeff", "pullPolicy": "IfNotPresent"},
            "existingSecret": "django-app-secrets", "replicaCount": 2,
        })

    def test_same_image_keeps_file_bytes_unchanged(self):
        original = f"# Keep this comment\nimage:\n  repository: {REPOSITORY}\n  tag: stable\n"
        result, content = self.update(original, tag="stable")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(content, original)

    def test_invalid_tag_does_not_change_file(self):
        original = "image:\n  repository: old\n  tag: bootstrap\n"
        for tag in ["", "bad tag", "../main", "x" * 129]:
            with self.subTest(tag=tag):
                result, content = self.update(original, tag=tag)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(content, original)

    def test_invalid_ecr_repository_does_not_change_file(self):
        original = "image:\n  repository: old\n  tag: bootstrap\n"
        for repository in ["docker.io/example/app", REPOSITORY + ":tag", "https://" + REPOSITORY]:
            with self.subTest(repository=repository):
                result, content = self.update(original, repository=repository)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(content, original)

    def test_missing_or_invalid_image_map_is_rejected_without_write(self):
        for original in ["replicaCount: 2\n", "image: old\n", "image: {}\n", "- invalid-root\n"]:
            with self.subTest(original=original):
                result, content = self.update(original)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(content, original)


if __name__ == "__main__":
    unittest.main()
