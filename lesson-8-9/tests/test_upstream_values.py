"""Render the pinned upstream charts. Set COURSE_CHART_CACHE after helm pull."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

import yaml

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.environ.get("COURSE_CHART_CACHE"), "Set COURSE_CHART_CACHE to the downloaded upstream charts.")
class UpstreamValuesTests(unittest.TestCase):
    def render(self, name, module, namespace, extra_values=()):
        chart = Path(os.environ["COURSE_CHART_CACHE"]) / name
        with tempfile.TemporaryDirectory() as directory:
            command = ["helm", "template", namespace, str(chart), "-n", namespace,
                       "-f", str(ROOT / "modules" / module / "values.yaml")]
            for index, value in enumerate(extra_values):
                path = Path(directory) / f"values-{index}.yaml"
                path.write_text(value)
                command += ["-f", str(path)]
            result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        return [d for d in yaml.safe_load_all(result.stdout) if d]

    def test_jenkins_controller_storage_and_agent_identity(self):
        docs = self.render("jenkins", "jenkins", "jenkins")
        services = [d for d in docs if d["kind"] == "Service"]
        self.assertTrue(all(d["spec"].get("type", "ClusterIP") == "ClusterIP" for d in services))
        pvc = next(d for d in docs if d["kind"] == "PersistentVolumeClaim")
        self.assertEqual(pvc["spec"]["storageClassName"], "course-gp3")
        self.assertEqual(pvc["spec"]["resources"]["requests"]["storage"], "8Gi")
        accounts = [d["metadata"]["name"] for d in docs if d["kind"] == "ServiceAccount"]
        self.assertIn("jenkins-agent", accounts)
        casc = next(yaml.safe_load(value) for d in docs if d["kind"] == "ConfigMap"
                    for value in d.get("data", {}).values() if "clouds:" in value)
        cloud = casc["jenkins"]["clouds"][0]["kubernetes"]
        self.assertEqual(cloud["name"], "kubernetes")
        self.assertEqual(cloud["namespace"], "jenkins")
        self.assertEqual(cloud["templates"][0]["serviceAccount"], "jenkins-agent")
        self.assertEqual(casc["jenkins"]["numExecutors"], 0)

    def test_terraform_jenkins_values_render_valid_configmap_names(self):
        result = subprocess.run([
            "terraform", f"-chdir={ROOT / 'platform'}", "test", "-json", "-verbose",
            "-filter=tests/platform.tftest.hcl",
        ], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        state = next(json.loads(line)["test_state"] for line in result.stdout.splitlines()
                     if json.loads(line).get("type") == "test_state"
                     and json.loads(line).get("@testrun") ==
                     "jenkins_uses_persistent_internal_controller_and_separate_agent")
        release = next(resource for resource in state["root_module"]["resources"]
                       if resource["address"] == "helm_release.jenkins")
        docs = self.render("jenkins", "jenkins", "jenkins", release["values"]["values"])
        maps = [d for d in docs if d["kind"] == "ConfigMap"]
        self.assertTrue(maps)
        for item in maps:
            name = item["metadata"]["name"]
            self.assertLessEqual(len(name), 253)
            self.assertRegex(name, r"^[a-z0-9]([-a-z0-9]*[a-z0-9])?(\.[a-z0-9]([-a-z0-9]*[a-z0-9])?)*$")

    def test_argo_cd_is_internal_and_keeps_tls(self):
        docs = self.render("argo-cd", "argo_cd", "argocd")
        service = next(d for d in docs if d["kind"] == "Service" and d["metadata"]["name"] == "argocd-server")
        self.assertEqual(service["spec"]["type"], "ClusterIP")
        params = next(d for d in docs if d["kind"] == "ConfigMap" and d["metadata"]["name"] == "argocd-cmd-params-cm")
        self.assertEqual(params["data"]["server.insecure"], "false")
        self.assertFalse(any(d["kind"] == "Ingress" for d in docs))


if __name__ == "__main__":
    unittest.main()
