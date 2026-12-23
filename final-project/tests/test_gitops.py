"""Check Argo CD resource ordering and its Git source from rendered charts."""
from pathlib import Path
import subprocess
import unittest

import yaml

ROOT = Path(__file__).resolve().parents[1]


def render(chart, *settings, success=True):
    command = ["helm", "template", "django", str(chart), "--namespace", "django", "--kube-version", "1.37.0"]
    for setting in settings:
        command += ["--set-string", setting]
    result = subprocess.run(command, capture_output=True, text=True)
    if success and result.returncode:
        raise AssertionError(result.stderr)
    return result, [d for d in yaml.safe_load_all(result.stdout) if d]


class GitOpsTests(unittest.TestCase):
    def test_database_and_config_exist_before_migration_and_web(self):
        _, docs = render(ROOT / "gitops-repo/charts/django-app")
        job = next(d for d in docs if d["kind"] == "Job")
        self.assertEqual(job["metadata"]["annotations"], {
            "argocd.argoproj.io/hook": "Sync",
            "argocd.argoproj.io/hook-delete-policy": "BeforeHookCreation,HookSucceeded",
            "argocd.argoproj.io/sync-wave": "-1",
        })
        self.assertTrue(job["metadata"]["name"].endswith("-migrate"))
        for d in docs:
            component = d["metadata"]["labels"].get("app.kubernetes.io/component")
            if d["kind"] == "ConfigMap" or component == "database":
                self.assertEqual(d["metadata"]["annotations"]["argocd.argoproj.io/sync-wave"], "-2")
        web = next(d for d in docs if d["kind"] == "Deployment" and d["metadata"]["labels"].get("app.kubernetes.io/component") == "web")
        self.assertEqual(web["metadata"]["annotations"]["argocd.argoproj.io/sync-wave"], "0")

    def test_new_tag_reaches_web_and_migration(self):
        _, docs = render(ROOT / "gitops-repo/charts/django-app", "image.tag=19-aabbccddeeff")
        images = [d["spec"]["template"]["spec"]["containers"][0]["image"] for d in docs
                  if d["kind"] == "Job" or (d["kind"] == "Deployment" and d["metadata"]["labels"].get("app.kubernetes.io/component") == "web")]
        self.assertEqual(len(images), 2)
        self.assertTrue(all(image.endswith(":19-aabbccddeeff") for image in images))

    def test_application_watches_main_and_uses_scoped_project(self):
        repo = "https://github.com/diagnosel/example-course-gitops.git"
        _, docs = render(ROOT / "modules/argo_cd/charts", "repository.url=" + repo)
        app = next(d for d in docs if d["kind"] == "Application")
        project = next(d for d in docs if d["kind"] == "AppProject")
        repository = next(d for d in docs if d["kind"] == "Secret")
        self.assertEqual(app["spec"]["source"], {"repoURL": repo, "targetRevision": "main", "path": "charts/django-app"})
        self.assertEqual(app["spec"]["destination"], {"server": "https://kubernetes.default.svc", "namespace": "django"})
        self.assertEqual(app["spec"]["project"], project["metadata"]["name"])
        self.assertEqual(project["spec"]["sourceRepos"], [repo])
        self.assertEqual(app["spec"]["syncPolicy"]["automated"], {"prune": True, "selfHeal": True, "allowEmpty": False})
        self.assertEqual(repository["stringData"], {"type": "git", "url": repo, "project": project["metadata"]["name"]})

    def test_missing_or_nonpersonal_repository_is_rejected(self):
        for settings in [(), ("repository.url=https://github.com/other/example.git",),
                         ("repository.url=https://github.com/diagnosel/goit-devops.git",),
                         ("repository.url=https://github.com/diagnosel/GoIT-DevOps.git",)]:
            result, _ = render(ROOT / "modules/argo_cd/charts", *settings, success=False)
            self.assertNotEqual(result.returncode, 0)


if __name__ == "__main__":
    unittest.main()
