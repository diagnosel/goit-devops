# DevOps final project

This folder starts from `lesson-8-9` at `a1e1f0b`. The RDS module and its tests come from `lesson-db-module` at `8154e71`. The local checks cover the database settings, clean Jenkins startup and monitoring configuration.

[Final project brief](https://www.edu.goit.global/uk/learn/28179789/32217374/39938451/homework)

## Database setup

- The Terraform root adds RDS PostgreSQL to the existing VPC's private subnets. RDS has encrypted storage and no public endpoint. Its security group accepts TCP 5432 from the EKS cluster security group used by the managed worker nodes.
- The `django_helm_values` output holds the RDS host, port and database name. It also sets `database.enabled` to false and asks Django to use TLS. The `platform/` Terraform root passes these values to the Argo CD Application.
- Before a future deployment, set up a dedicated database user for Django. Use the RDS-managed master secret only for database setup. Terraform exports its ARN. Create the `django` namespace and populate `django-app-secrets` with `POSTGRES_USER`, `POSTGRES_PASSWORD` and `DJANGO_SECRET_KEY` before the first Argo CD sync. Keep these values outside Git, Terraform inputs and state.
- The Deployment and migration Job use the same ConfigMap and Secret. The chart's default mode still supports PostgreSQL inside Kubernetes for the earlier local checks.
- `sslmode=require` encrypts the connection. Add the RDS CA bundle and use `verify-full` if the deployment needs to verify the database hostname.

After an approved infrastructure deployment, run this from the project root to pass the non-secret settings to the platform root:

```sh
terraform output -json django_helm_values |
  python3 -c 'import json, sys; print(json.dumps({"django_helm_values": json.load(sys.stdin)}))' \
  > platform/database.auto.tfvars.json
```

## Local checks

Use Terraform and Helm in the course VM. These Terraform test files mock their AWS, Helm and Kubernetes providers. Initialization uses public provider packages with the backend disabled.

```sh
terraform fmt -check -recursive
terraform init -backend=false -input=false -lockfile=readonly
terraform validate
terraform test
terraform -chdir=platform init -backend=false -input=false -lockfile=readonly
terraform -chdir=platform validate
terraform -chdir=platform test
KUBECONFIG=/dev/null python3 -m unittest discover -s tests -p test_chart.py -v
```

The chart tests use `helm template` for both the Argo CD Application and Django. They check that the RDS settings reach the ConfigMap, both workloads use the expected references, and no in-cluster database is created in RDS mode.

### Results

Checked on Ubuntu 24.04.4 LTS ARM64 with Terraform 1.17.2 and Helm 4.3.2.

- Terraform format and validation passed. The infrastructure root passed 13 mock tests. The platform root passed 6 mock tests.
- The Django and Argo CD charts passed strict Helm lint. All 13 chart tests passed.
- A separate render used the actual `django_helm_values` output from the mock test. Argo CD passed `final-project-db.example.invalid:5432` to the Django ConfigMap. The Deployment and migration Job both used that ConfigMap and `django-app-secrets`. The render contained zero in-cluster PostgreSQL resources.

### Files changed for this stage

| Area | Files |
| --- | --- |
| Infrastructure | `main.tf`, `outputs.tf`, `modules/eks/outputs.tf`, `modules/rds/` |
| Argo CD handoff | `platform/main.tf`, `platform/variables.tf`, `modules/argo_cd/argo_cd.tf`, `modules/argo_cd/variables.tf`, `modules/argo_cd/charts/values.yaml`, `modules/argo_cd/charts/templates/application.yaml` |
| Django | `app/config/settings.py`, `gitops-repo/charts/django-app/templates/configmap.yaml`, `gitops-repo/charts/django-app/templates/migrations.yaml` |
| Tests | `tests/lab.tftest.hcl`, `tests/rds.tftest.hcl`, `platform/tests/platform.tftest.hcl`, `tests/test_chart.py` |

## Jenkins startup

JCasC creates the `course-final-django` Pipeline job and the `gitops-writer` credential. The job reads `final-project/Jenkinsfile` from the `final-project` branch of `https://github.com/diagnosel/goit-devops.git`. It uses the GitOps repository URL from the platform inputs when it updates the image tag.

Before an approved deployment, create the `jenkins` namespace and the `jenkins-gitops-writer` Kubernetes Secret with keys `username` and `token`. Use a token with write access to the selected GitOps repository. The Jenkins Helm chart mounts these keys as read-only files. JCasC reads them at startup. Keep secret values outside Helm values, Terraform inputs and Git.

### Local results

- Jenkins 2.580.3 and Job DSL 3759.v91c1108cc4dd ran in Docker in the course VM. The test checked that `JENKINS_HOME` was empty before startup. The controller used the rendered Helm JCasC files, test secrets and a disabled network.
- The job appeared with the expected repository, branch and script path. The `gitops-writer` username and token matched both mounted test files. The Jenkinsfile passed the Declarative Pipeline validator. No build ran.
- Terraform platform validation and all 6 mock tests passed. All 27 Python checks passed, including the rendered Helm Secret mounts and the Git askpass helper.

Files updated for this stage are `modules/jenkins/values.yaml`, `Jenkinsfile`, `ci/push_values.sh`, `tests/test_upstream_values.py`, `tests/test_push_values.py` and this README.

## Monitoring

`platform/` calls `modules/monitoring/` to install two Helm releases in the `monitoring` namespace. The module pins the Prometheus chart to 31.3.1 and the Grafana chart to 15.5.3.

- Prometheus collects Kubernetes metrics, including Deployment and HPA data from kube-state-metrics. It keeps up to one day of metrics in temporary storage for the lab.
- Grafana loads the Prometheus data source at `http://prometheus-server.monitoring.svc:80` and the **Django scaling** dashboard from project files. The dashboard shows available Deployment replicas and current and desired HPA replicas.
- Before an approved platform deployment, create the `monitoring` namespace and the `grafana-admin` Kubernetes Secret with keys `admin-user` and `admin-password`. Grafana reads the values from that Secret.
- Use the `prometheus_access_command` and `grafana_access_command` platform outputs for local port forwarding on ports 9090 and 3000. Both services use `ClusterIP`.

[Topic 11 practice](https://www.edu.goit.global/uk/learn/28179789/32217374/40333994/training?blockId=40334984) · [Grafana provisioning](https://grafana.com/docs/grafana/latest/administration/provisioning/)

### Repeat the monitoring render check

Run from the project root after initializing the platform with the backend disabled.

```sh
export COURSE_CHART_CACHE="$(mktemp -d)"
helm pull prometheus --repo https://prometheus-community.github.io/helm-charts \
  --version 31.3.1 --untar --untardir "$COURSE_CHART_CACHE"
helm pull grafana --repo https://grafana-community.github.io/helm-charts \
  --version 15.5.3 --untar --untardir "$COURSE_CHART_CACHE"
terraform -chdir=platform test
KUBECONFIG=/dev/null python3 -m unittest discover -s tests -p test_upstream_values.py -k monitoring -v
```

The render check uses the Helm values from the Terraform mock result. It checks the internal services, kube-state-metrics discovery, data source, dashboard mount and Grafana Secret references.

On Ubuntu 24.04.4 LTS ARM64, Terraform 1.17.2 passed format, validation and all 7 platform mock tests. Helm 4.3.2 passed strict lint for both monitoring charts. All 28 local Python checks passed, including the monitoring render check. No monitoring components were deployed.

Files updated for this stage are `modules/monitoring/`, `platform/main.tf`, `platform/outputs.tf`, `platform/tests/platform.tftest.hcl`, `tests/test_upstream_values.py` and this README.

## First AWS run preparation

The [AWS run plan](aws-run-plan.md) lists the resource names, regional rates, five-hour cost estimate and cleanup order. Use `bootstrap/` to create the dedicated backend. The infrastructure and platform use separate state keys in that backend. Delete the backend after both remote states are empty.

Local checks in the Ubuntu course VM passed with Terraform 1.17.2 and Helm 4.3.2. Bootstrap passed 1 mock test, infrastructure passed 13 and platform passed 7. All 28 Python checks and both chart lints passed.

Files updated for this stage include `bootstrap/`, the root and platform `backend.tf` files, `backend.hcl.example`, `main.tf`, `variables.tf`, `outputs.tf`, `terraform.tfvars.example`, `modules/ecr/outputs.tf`, `platform/variables.tf`, `Jenkinsfile`, `gitops-repo/`, `ci/verify.sh`, and their tests.

Publish the source branch and select the final GitOps repository before the first build. The live checks include CI/CD, RDS access and migrations, Prometheus targets, Grafana dashboard data and HPA scaling under load.
