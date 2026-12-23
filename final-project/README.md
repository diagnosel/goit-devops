# DevOps final project

Terraform creates the AWS network, EKS cluster, ECR repository and private PostgreSQL database. Jenkins builds the Django image and updates a separate GitOps repository. Argo CD syncs the Helm chart to EKS. Prometheus and Grafana show how Django scales under load.

[GoIT final project requirements](https://www.edu.goit.global/uk/learn/28179789/32217374/39938451/homework) · [Source branch](https://github.com/diagnosel/goit-devops/tree/final-project/final-project) · [GitOps repository](https://github.com/diagnosel/goit-devops-final-gitops)

## AWS run and cleanup

The first run used the training account ending in `5248` in `eu-north-1` on 23 December 2026. It ran from 18:29:53 to 19:16:40 UTC, including cleanup. Total time was **46 minutes 47 seconds** against the five-hour limit.

| Check | Observed result |
| --- | --- |
| Jenkins, ECR and GitOps | JCasC created the `course-final-django` job and the `gitops-writer` credential. Two builds from source revision `e386ba2` pushed tags `1-e386ba2c64ab` and `2-e386ba2c64ab` to ECR and updated GitOps. |
| Argo CD and Django | Both GitOps revisions reached `Synced` and `Healthy`. Both migration Jobs passed. The public Django endpoint returned HTTP 200. |
| RDS | Django wrote and read a row in a temporary table over TLS in PostgreSQL `course_db`. |
| Prometheus and Grafana | Prometheus returned live Deployment and HPA metrics. Grafana passed its data source health check and loaded the Django scaling dashboard. |
| Load and autoscaling | Ready replicas rose from 2 to 4. Peak CPU was 82%. Of 8,555 HTTP requests, 8,540 passed the load check. The cause of the other 15 is unknown. |
| Cleanup | Terraform removed 6 platform, 45 infrastructure and 6 backend objects. All three states were empty after their destroy steps. Independent AWS checks found zero matches across 20 groups of run resources. The temporary GitOps token was revoked and its local file was removed. |
| Credits | The account still showed an active Free plan and $158.96 in credits after cleanup. The budget was $6 in credits. The final billed cost was still pending. |

The AWS results apply to the linked source revision. The submission ZIP uses the GoIT paths `Django/` and `charts/` and includes a local Compose setup. These changes were checked locally.

[AWS run details](aws-run-result.md) · [Source revision](https://github.com/diagnosel/goit-devops/tree/e386ba2c64ab9b8203f093a3e383e6618815dae0/final-project) · [First GitOps update](https://github.com/diagnosel/goit-devops-final-gitops/commit/0b80e2846dbae396ffe8101b157e6d93466eac9b) · [Second GitOps update](https://github.com/diagnosel/goit-devops-final-gitops/commit/5789cbc22eabff2ff760d5a87798f1a6ae1905c9)

## GoIT requirements

| GoIT criterion | Evidence |
| --- | --- |
| Architecture and structure (20 points) | Root Terraform files and reusable modules in `modules/`. `bootstrap/` creates S3 and DynamoDB before remote state is used. The root creates the AWS infrastructure. `platform/` installs tools after EKS is ready. The two remote roots use separate state keys. |
| VPC, IAM and security groups (20 points) | `modules/vpc/`, `modules/eks/`, `modules/rds/` and `main.tf` define the network, IAM roles and access rules. RDS uses encrypted storage and private subnets. Its security group accepts PostgreSQL traffic from the EKS security group. |
| Django and CI/CD in AWS (30 points) | `Django/Jenkinsfile`, `modules/jenkins/`, `modules/argo_cd/` and `charts/django-app/` define the Jenkins to ECR to GitOps to Argo CD flow. The live run published and deployed two image tags. |
| Monitoring and autoscaling (20 points) | `modules/monitoring/` installs Prometheus and Grafana and provisions the scaling dashboard. The Django chart has an HPA. The AWS load test increased ready replicas from 2 to 4. |
| Documentation (10 points) | This README, the [run plan](aws-run-plan.md) and the [run results](aws-run-result.md) cover setup, verification and cleanup. |

## Run Django locally

From the project root, use Docker with the Compose plugin. These commands generate two temporary values for local testing. Keep them in the same terminal session until you finish.

```sh
cd Django
export DJANGO_SECRET_KEY="$(python3 -c 'import secrets; print(secrets.token_hex(32))')"
export POSTGRES_PASSWORD="$(python3 -c 'import secrets; print(secrets.token_hex(24))')"
docker compose up --build --wait
curl --fail http://127.0.0.1:8000/
docker compose exec -T web python manage.py test
```

Django starts after PostgreSQL is ready and runs migrations before serving traffic. Compose waits for Django to respond before returning. The JSON response includes `"database": "course_db"`. Set `DJANGO_LOCAL_PORT` if port 8000 is in use.

After testing, remove the Compose containers and network with `docker compose down`. Run `docker compose down --volumes` to also delete the local test database. Keep the same database password when reusing the volume.

## Verify the infrastructure and charts locally

Use the course VM with Terraform 1.17.2, Helm 4.3.2, Python 3 and PyYAML. The Terraform tests use mocked providers and disable the backend during init. Set `COURSE_CHART_CACHE` to a directory that contains the pinned Jenkins, Argo CD, Prometheus and Grafana charts. The commands below download the charts from their official repositories.

```sh
export COURSE_CHART_CACHE="$(mktemp -d)"
helm pull jenkins --repo https://charts.jenkins.io \
  --version 5.15.9 --untar --untardir "$COURSE_CHART_CACHE"
helm pull argo-cd --repo https://argoproj.github.io/argo-helm \
  --version 10.20.9 --untar --untardir "$COURSE_CHART_CACHE"
helm pull prometheus --repo https://prometheus-community.github.io/helm-charts \
  --version 31.3.1 --untar --untardir "$COURSE_CHART_CACHE"
helm pull grafana --repo https://grafana-community.github.io/helm-charts \
  --version 15.5.3 --untar --untardir "$COURSE_CHART_CACHE"
KUBECONFIG=/dev/null sh ci/verify.sh
```

The checks cover Terraform formatting and validation, backend isolation, RDS settings, Helm lint, Jenkins startup configuration, GitOps updates, monitoring and the chart's HPA. The Django and migration workloads use the same database ConfigMap and Secret.

## Deploy to AWS

Follow the [AWS run plan](aws-run-plan.md) for backend setup, resource names, cost controls, deployment order and cleanup. Use the source branch and GitOps repository linked above. The GitOps chart path is `charts/django-app` on `main`. Jenkins reads `final-project/Django/Jenkinsfile` when the source branch contains the submission layout.

Before the first Argo CD sync, set up a dedicated database user and create the `django-app-secrets` Secret in `django` with `POSTGRES_USER`, `POSTGRES_PASSWORD` and `DJANGO_SECRET_KEY`. Use the RDS master secret only for database setup. The platform receives the database host, port and name from the infrastructure output. RDS mode turns off the in-cluster database and uses `sslmode=require`.

From the infrastructure root, pass database settings to the platform without copying database credentials.

```sh
terraform output -json django_helm_values |
  python3 -c 'import json, sys; print(json.dumps({"django_helm_values": json.load(sys.stdin)}))' \
  > platform/database.auto.tfvars.json
```

Before applying the platform, create `jenkins-gitops-writer` in `jenkins` with `username` and `token`, and `grafana-admin` in `monitoring` with `admin-user` and `admin-password`. The Jenkins token needs write access to the GitOps repository. Keep credentials outside Git and the submission ZIP.

| Tool | Platform port-forward output | Local address |
| --- | --- | --- |
| Jenkins | `jenkins_access_command` | `http://127.0.0.1:8080` |
| Argo CD | `argo_cd_access_command` | `https://127.0.0.1:8443` |
| Prometheus | `prometheus_access_command` | `http://127.0.0.1:9090` |
| Grafana | `grafana_access_command` | `http://127.0.0.1:3000` |

Run `terraform -chdir=platform output -raw jenkins_initial_password_command` or `terraform -chdir=platform output -raw argo_cd_initial_password_command` to get the matching Kubernetes command. Run that command in a private terminal with the correct kubeconfig. The outputs contain commands. The passwords stay in Kubernetes Secrets.

[GoIT topic 11 practice](https://www.edu.goit.global/uk/learn/28179789/32217374/40333994/training?blockId=40334984)
