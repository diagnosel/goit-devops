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
    def render(self, name, namespace, values, *, release_name=None):
        chart = Path(os.environ["COURSE_CHART_CACHE"]) / name
        with tempfile.TemporaryDirectory() as directory:
            command = ["helm", "template", release_name or name, str(chart),
                       "-n", namespace, "--kube-version", "1.37.0"]
            for index, value in enumerate(values):
                path = Path(directory) / f"values-{index}.yaml"
                path.write_text(value)
                command += ["-f", str(path)]
            result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        return [d for d in yaml.safe_load_all(result.stdout) if d]

    def test_jenkins_controller_storage_and_agent_identity(self):
        docs = self.render("jenkins", "jenkins", [(ROOT / "modules/jenkins/values.yaml").read_text()])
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
        release, = self.mock_releases("jenkins_uses_persistent_internal_controller_and_separate_agent")
        docs = self.render(release["name"], release["namespace"], release["values"])
        maps = [d for d in docs if d["kind"] == "ConfigMap"]
        self.assertTrue(maps)
        for item in maps:
            name = item["metadata"]["name"]
            self.assertLessEqual(len(name), 253)
            self.assertRegex(name, r"^[a-z0-9]([-a-z0-9]*[a-z0-9])?(\.[a-z0-9]([-a-z0-9]*[a-z0-9])?)*$")
        pipeline = next(yaml.safe_load(d["data"]["course-pipeline.yaml"]) for d in maps
                        if "course-pipeline.yaml" in d.get("data", {}))
        credential = pipeline["credentials"]["system"]["domainCredentials"][0]["credentials"][0]["usernamePassword"]
        self.assertEqual(credential["id"], "gitops-writer")
        self.assertEqual(credential["username"], "${jenkins-gitops-writer-username}")
        self.assertEqual(credential["password"], "${jenkins-gitops-writer-token}")
        self.assertIn("'gitops-writer'", (ROOT / "Django" / "Jenkinsfile").read_text())
        self.assertIn("scriptPath('final-project/Django/Jenkinsfile')", pipeline["jobs"][0]["script"])
        pod = next(d["spec"]["template"]["spec"] for d in docs if d["kind"] == "StatefulSet")
        projected = next(v for v in pod["volumes"] if v["name"] == "jenkins-secrets")["projected"]["sources"]
        self.assertEqual(
            {item["key"]: item["path"] for source in projected
             if source["secret"]["name"] == "jenkins-gitops-writer" for item in source["secret"]["items"]},
            {"username": "jenkins-gitops-writer-username", "token": "jenkins-gitops-writer-token"},
        )

    def test_argo_cd_is_internal_and_keeps_tls(self):
        docs = self.render("argo-cd", "argocd", [(ROOT / "modules/argo_cd/values.yaml").read_text()],
                           release_name="argocd")
        service = next(d for d in docs if d["kind"] == "Service" and d["metadata"]["name"] == "argocd-server")
        self.assertEqual(service["spec"]["type"], "ClusterIP")
        params = next(d for d in docs if d["kind"] == "ConfigMap" and d["metadata"]["name"] == "argocd-cmd-params-cm")
        self.assertEqual(params["data"]["server.insecure"], "false")
        self.assertFalse(any(d["kind"] == "Ingress" for d in docs))

    def mock_releases(self, run):
        result = subprocess.run([
            "terraform", f"-chdir={ROOT / 'platform'}", "test", "-json", "-verbose",
            "-filter=tests/platform.tftest.hcl",
        ], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout[-4000:])
        state = next(event["test_state"] for event in map(json.loads, result.stdout.splitlines())
                     if event.get("type") == "test_state" and event.get("@testrun") == run)
        return [resource["values"] for resource in state["root_module"]["resources"]
                if resource["type"] == "helm_release"]

    def test_monitoring_renders_matching_services_and_provisioning(self):
        releases = self.mock_releases("monitoring_releases_use_internal_services_and_project_files")
        self.assertEqual({release["name"] for release in releases}, {"prometheus", "grafana"})
        docs = {}
        for release in releases:
            chart = Path(os.environ["COURSE_CHART_CACHE"]) / release["chart"]
            self.assertEqual(yaml.safe_load((chart / "Chart.yaml").read_text())["version"], release["version"])
            for doc in self.render(release["name"], release["namespace"], release["values"]):
                docs[(doc["kind"], doc["metadata"]["name"])] = doc
        for name in ["prometheus-server", "grafana"]:
            service = docs["Service", name]["spec"]
            self.assertEqual(service["type"], "ClusterIP")
            self.assertEqual(service["ports"][0]["port"], 80)
        state_metrics = docs["Service", "prometheus-kube-state-metrics"]
        self.assertEqual(state_metrics["metadata"]["annotations"]["prometheus.io/scrape"], "true")
        scrape = yaml.safe_load(docs["ConfigMap", "prometheus-server"]["data"]["prometheus.yml"])
        endpoints = next(job for job in scrape["scrape_configs"]
                         if job["job_name"] == "kubernetes-service-endpoints")
        self.assertTrue(any(rule.get("source_labels") == ["__meta_kubernetes_service_annotation_prometheus_io_scrape"]
                            and rule.get("action") == "keep" for rule in endpoints["relabel_configs"]))

        grafana_config = docs["ConfigMap", "grafana"]["data"]
        datasource, = yaml.safe_load(grafana_config["datasources.yaml"])["datasources"]
        self.assertEqual(datasource["url"], "http://prometheus-server.monitoring.svc:80")
        self.assertTrue(datasource["isDefault"])
        provider, = yaml.safe_load(grafana_config["dashboardproviders.yaml"])["providers"]
        dashboard_file = "django-scaling.json"
        dashboard = json.loads(docs["ConfigMap", "grafana-dashboards-course"]["data"][dashboard_file])
        self.assertEqual(dashboard["uid"], "course-django-scaling")
        self.assertTrue(dashboard["panels"])
        self.assertTrue(all(panel["datasource"]["uid"] == datasource["uid"] for panel in dashboard["panels"]))
        queries = " ".join(target["expr"] for panel in dashboard["panels"] for target in panel["targets"])
        self.assertIn("container_cpu_usage_seconds_total", queries)
        self.assertIn("kubernetes-nodes-cadvisor", [job["job_name"] for job in scrape["scrape_configs"]])
        pod = docs["Deployment", "grafana"]["spec"]["template"]["spec"]
        container = next(item for item in pod["containers"] if item["name"] == "grafana")
        self.assertIn(provider["options"]["path"] + "/" + dashboard_file,
                      [mount["mountPath"] for mount in container["volumeMounts"]])
        for name, key in [("GF_SECURITY_ADMIN_USER", "admin-user"), ("GF_SECURITY_ADMIN_PASSWORD", "admin-password")]:
            env = next(item for item in container["env"] if item["name"] == name)
            self.assertEqual(env["valueFrom"]["secretKeyRef"], {"name": "grafana-admin", "key": key})
        self.assertNotIn(("Secret", "grafana"), docs)


if __name__ == "__main__":
    unittest.main()
