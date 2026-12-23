"""Check rendered chart connections without a Kubernetes cluster or AWS."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

import yaml

CHART = Path(__file__).resolve().parents[1] / "gitops-repo" / "charts" / "django-app"
ARGO_CHART = Path(__file__).resolve().parents[1] / "modules" / "argo_cd" / "charts"


class ChartTests(unittest.TestCase):
    def render(self, *settings, release="hw89", success=True, chart=CHART, values=None):
        command = ["helm", "template", release, str(chart), "--namespace", "hw89-test", "--kube-version", "1.37.0"]
        for setting in settings:
            command += ["--set", setting]
        with tempfile.TemporaryDirectory() as folder:
            if values is not None:
                values_path = Path(folder) / "values.yaml"
                values_path.write_text(yaml.safe_dump(values), encoding="utf-8")
                command += ["-f", str(values_path)]
            result = subprocess.run(command, capture_output=True, text=True, env={**os.environ, "KUBECONFIG": "/dev/null"})
        if not success:
            self.assertNotEqual(result.returncode, 0, "Invalid settings must be rejected.")
            return result.stderr
        self.assertEqual(result.returncode, 0, result.stderr)
        return [document for document in yaml.safe_load_all(result.stdout) if document]

    def one(self, documents, kind, component=None):
        matches = [d for d in documents if d["kind"] == kind and (
            component is None or d["metadata"]["labels"].get("app.kubernetes.io/component") == component
        )]
        self.assertEqual(len(matches), 1, (kind, component, matches))
        return matches[0]

    def test_default_resources_and_x86_ecr_image(self):
        documents = self.render()
        self.assertEqual(sorted(d["kind"] for d in documents),
                         sorted(["Deployment", "Deployment", "Service", "Service", "ConfigMap", "HorizontalPodAutoscaler", "Job"]))
        self.assertTrue(all(d["metadata"]["namespace"] == "hw89-test" for d in documents))
        web = self.one(documents, "Deployment", "web")["spec"]["template"]["spec"]
        self.assertIn(".dkr.ecr.eu-north-1.amazonaws.com/final-project-django:bootstrap", web["containers"][0]["image"])
        self.assertEqual(web["nodeSelector"]["kubernetes.io/arch"], "amd64")
        self.assertEqual(web["containers"][0]["command"][0], "gunicorn")

    def test_services_route_only_to_their_own_pods(self):
        documents = self.render("service.port=8080")
        for component in ["web", "database"]:
            deployment = self.one(documents, "Deployment", component)
            service = self.one(documents, "Service", component)
            labels = deployment["spec"]["template"]["metadata"]["labels"]
            self.assertTrue(all(labels.get(k) == v for k, v in service["spec"]["selector"].items()))
            container = deployment["spec"]["template"]["spec"]["containers"][0]
            ports = {p["name"]: p["containerPort"] for p in container["ports"]}
            self.assertIn(service["spec"]["ports"][0]["targetPort"], ports)
        web_service = self.one(documents, "Service", "web")
        self.assertEqual(web_service["spec"]["type"], "LoadBalancer")
        self.assertEqual(web_service["spec"]["ports"][0]["port"], 8080)
        self.assertNotIn("loadBalancerClass", web_service["spec"])

    def test_config_and_secrets_are_consumed_by_web_and_migrations(self):
        documents = self.render("existingSecret=custom-course-secret")
        config = self.one(documents, "ConfigMap")
        database_service = self.one(documents, "Service", "database")
        self.assertEqual(config["data"]["POSTGRES_HOST"], database_service["metadata"]["name"])
        self.assertNotIn("POSTGRES_PASSWORD", config["data"])
        self.assertNotIn("DJANGO_SECRET_KEY", config["data"])
        self.assertTrue(all(isinstance(v, str) for v in config["data"].values()))
        pods = [self.one(documents, "Deployment", "web"), self.one(documents, "Job")]
        for resource in pods:
            env = resource["spec"]["template"]["spec"]["containers"][0]["envFrom"]
            self.assertIn({"configMapRef": {"name": config["metadata"]["name"]}}, env)
            self.assertIn({"secretRef": {"name": "custom-course-secret"}}, env)
        db = self.one(documents, "Deployment", "database")["spec"]["template"]["spec"]["containers"][0]
        password = next(e for e in db["env"] if e["name"] == "POSTGRES_PASSWORD")
        self.assertEqual(password["valueFrom"]["secretKeyRef"], {"name": "custom-course-secret", "key": "POSTGRES_PASSWORD"})

    def test_hpa_controls_web_with_cpu_requests(self):
        documents = self.render()
        deployment = self.one(documents, "Deployment", "web")
        self.assertNotIn("replicas", deployment["spec"])
        hpa = self.one(documents, "HorizontalPodAutoscaler")["spec"]
        self.assertEqual((hpa["minReplicas"], hpa["maxReplicas"]), (2, 6))
        self.assertEqual(hpa["scaleTargetRef"], {"apiVersion": "apps/v1", "kind": "Deployment", "name": deployment["metadata"]["name"]})
        metric = hpa["metrics"][0]["resource"]
        self.assertEqual(metric["name"], "cpu")
        self.assertEqual(metric["target"], {"type": "Utilization", "averageUtilization": 70})
        container = deployment["spec"]["template"]["spec"]["containers"][0]
        self.assertEqual(container["resources"]["requests"]["cpu"], "100m")
        self.assertEqual(container["readinessProbe"]["httpGet"]["httpHeaders"], [{"name": "Host", "value": "localhost"}])
        self.assertIn("localhost", self.one(documents, "ConfigMap")["data"]["DJANGO_ALLOWED_HOSTS"].split(","))

    def test_one_job_runs_migrations_and_web_does_not(self):
        documents = self.render()
        job = self.one(documents, "Job")["spec"]
        self.assertEqual((job["completions"], job["parallelism"]), (1, 1))
        pod = job["template"]["spec"]
        self.assertEqual(pod["containers"][0]["command"], ["python", "manage.py", "migrate", "--noinput"])
        self.assertEqual(pod["restartPolicy"], "Never")
        self.assertIn("pg_isready", " ".join(pod["initContainers"][0]["command"]))
        web = self.one(documents, "Deployment", "web")["spec"]["template"]["spec"]["containers"][0]
        self.assertNotIn("migrate", " ".join(web["command"]))
        self.assertIn("tcpSocket", web["livenessProbe"])

    def test_disabling_hpa_uses_the_requested_replica_count(self):
        documents = self.render("autoscaling.enabled=false", "replicaCount=3")
        self.assertFalse(any(d["kind"] == "HorizontalPodAutoscaler" for d in documents))
        self.assertEqual(self.one(documents, "Deployment", "web")["spec"]["replicas"], 3)

    def test_readiness_host_remains_allowed_with_custom_or_empty_hosts(self):
        for host in ["course.example", ""]:
            with self.subTest(host=host):
                documents = self.render("config.DJANGO_ALLOWED_HOSTS=" + host)
                hosts = self.one(documents, "ConfigMap")["data"]["DJANGO_ALLOWED_HOSTS"].split(",")
                self.assertIn("localhost", hosts)
                if host:
                    self.assertIn(host, hosts)

    def test_external_database_does_not_create_an_internal_database(self):
        connection = {
            "POSTGRES_HOST": "final-project-db.example.invalid",
            "POSTGRES_PORT": "5432",
            "POSTGRES_DB": "course_db",
            "POSTGRES_SSLMODE": "require",
        }
        application_chart = self.render(
            chart=ARGO_CHART,
            values={
                "repository": {"url": "https://github.com/diagnosel/example-course-gitops.git"},
                "application": {"helmValues": {"database": {"enabled": False}, "config": connection}},
            },
        )
        application = self.one(application_chart, "Application")
        documents = self.render(values=application["spec"]["source"]["helm"]["valuesObject"])
        self.assertFalse(any(d["metadata"]["labels"].get("app.kubernetes.io/component") == "database" for d in documents))
        config = self.one(documents, "ConfigMap")
        self.assertEqual({key: config["data"][key] for key in connection}, connection)
        self.assertNotIn("POSTGRES_USER", config["data"])
        self.assertNotIn("POSTGRES_PASSWORD", config["data"])
        web = self.one(documents, "Deployment", "web")["spec"]["template"]["spec"]
        job = self.one(documents, "Job")["spec"]["template"]["spec"]
        config_ref = {"configMapRef": {"name": config["metadata"]["name"]}}
        for container in [web["containers"][0], job["containers"][0]]:
            self.assertIn(config_ref, container["envFrom"])
            self.assertIn({"secretRef": {"name": "django-app-secrets"}}, container["envFrom"])
        readiness_check = job["initContainers"][0]
        self.assertIn(config_ref, readiness_check["envFrom"])
        self.assertEqual(readiness_check["env"], [{
            "name": "POSTGRES_USER",
            "valueFrom": {"secretKeyRef": {"name": "django-app-secrets", "key": "POSTGRES_USER"}},
        }])

    def test_external_database_requires_an_endpoint(self):
        self.assertIn("external database endpoint", self.render("database.enabled=false", success=False))

    def test_releases_have_separate_resource_names(self):
        first = self.render(release="first")
        second = self.render(release="second")
        self.assertFalse({d["metadata"]["name"] for d in first} & {d["metadata"]["name"] for d in second})

    def test_long_release_names_keep_distinct_resource_names(self):
        prefix = "a" * 45
        first = self.render(release=prefix + "-one")
        second = self.render(release=prefix + "-two")
        self.assertFalse({d["metadata"]["name"] for d in first} & {d["metadata"]["name"] for d in second})
        self.assertTrue(all(len(d["metadata"]["name"]) <= 63 for d in first + second))

    def test_configmap_rejects_passwords_and_secret_keys(self):
        for setting in ["config.POSTGRES_PASSWORD=example-only", "config.DJANGO_SECRET_KEY=example-only"]:
            with self.subTest(setting=setting):
                self.assertIn("Secret", self.render(setting, success=False))

    def test_hpa_rejects_missing_cpu_request_and_reversed_bounds(self):
        for setting in ["resources.requests.cpu=", "autoscaling.maxReplicas=1"]:
            with self.subTest(setting=setting):
                self.render(setting, success=False)


if __name__ == "__main__":
    unittest.main(verbosity=2)
