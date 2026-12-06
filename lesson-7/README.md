# HW7: Helm and Amazon EKS

[GoIT assignment](https://www.edu.goit.global/uk/learn/28179789/32217374/38911114/homework)

This project was deployed and tested in AWS eu-north-1 on 6 December 2026. One private x86 worker ran Django and PostgreSQL through Helm. Public HTTP returned the expected database response. Both Django database tests passed. HPA scaled Ready web pods from 2 to 4 and back to 2 in the first load, then from 2 to 3 and back to 2 in a repeat with error details. The repeat completed 3,500 valid requests without failures. The first load recorded 22 unclassified client failures; both results are kept in the [verification record](evidence/aws-verification.md). All 39 managed AWS objects and the recorded lab child resources were removed. Independent AWS checks passed at 21:52 UTC.

Terraform validation, all 7 mocked runs, Helm strict lint and all 12 chart tests passed. The original ARM64 image passed its local system checks. The revised x86 image passed BuildKit system and UID checks, then ran natively on the AWS worker. Earlier local schema checks covered 18 rendered documents. Live Kubernetes accepted the current chart.

## Structure

```text
lesson-7/
  main.tf, backend.tf, outputs.tf, variables.tf, versions.tf
  backend.hcl.example, terraform.tfvars.example
  modules/
    s3-backend/    # Private versioned state bucket and DynamoDB lock table
    vpc/           # Three public/private subnet pairs and one NAT Gateway
    ecr/           # Private image repository with scanning and immutable tags
    eks/           # Cluster, IAM roles, admin access, worker and Metrics Server
  app/             # Django and Dockerfile adapted from HW4
  charts/django-app/
    Chart.yaml, values.yaml
    templates/
      deployment.yaml, service.yaml, configmap.yaml, hpa.yaml
      database.yaml, migrations.yaml, _helpers.tpl
  tests/
    lab.tftest.hcl  # Terraform tests with a mocked AWS provider
    test_chart.py  # Checks real Helm output without a cluster
```

## How it works

1. Terraform creates the state backend, network, ECR repository and EKS cluster.
2. One x86 `c7i-flex.large` worker runs in private subnets. Its IAM role permits ECR image pulls and the VPC CNI. The NAT Gateway provides outbound access.
3. A named IAM role or user gets cluster admin access. Public API access is limited to supplied IPv4 CIDRs, normally your address with `/32`. Workers use the private API endpoint.
4. Helm starts PostgreSQL on an internal Service and one migration Job. The Job waits for the database, then runs `manage.py migrate` once for that release revision.
5. Web pods run Gunicorn directly. The chart disables the Gunicorn 27 control socket so it does not try to write under the read-only home directory. They load non-secret settings through ConfigMap `envFrom` and secret values through a pre-created Secret. They do not run migrations at startup.
6. The public LoadBalancer Service routes to web pods. The default standard EKS Service controller creates a Classic Load Balancer. The chart does not claim to install the newer AWS Load Balancer Controller.
7. Metrics Server supplies CPU metrics. HPA controls 2-6 web pods with a 70% utilization target relative to their `100m` CPU requests. Controller tolerance and stabilization mean scaling is not immediate at exactly 70%.

## Lab choices and limits

- The VPC design comes from HW5. Those resources were deleted after that homework. This configuration recreates the design with new IDs. This runbook is only for a new lab-owned state and newly created resources. If a course VPC or matching resources already exist, stop before apply or import. Prepare a separate reuse design that reads existing subnet IDs without owning or deleting that network. Never use this full cleanup procedure on state containing imported or shared resources.
- The Region is Stockholm (`eu-north-1`), as used by the personal course project. EKS 1.37 is the proposed version. Confirm Regional availability, account access, quotas and standard support before an approved apply. Extended support is disabled by `support_type = "STANDARD"`.
- One worker and one NAT keep the lab small. The selected `c7i-flex.large` and its EKS AL2023 x86 AMI were confirmed as Free Tier eligible in this account. A supported instance type is not always eligible for a Free plan; credits alone do not remove that restriction. This is not a highly available cluster. HPA scales pods; it does not add EC2 nodes. The worker must have room for six web pods, PostgreSQL and system pods.
- Metrics Server is a managed community add-on with `replicas = 1`. Before cloud approval, check the default compatible add-on version and its configuration schema with `describe-addon-versions` and `describe-addon-configuration`. Mocked tests cannot prove that an AWS add-on accepts this setting.
- The CNI policy is attached to the worker role for this short lab. A separate CNI role is a better choice for a production cluster.
- The plain LoadBalancer Service uses the built-in controller for this assignment. AWS recommends its newer controller for new production workloads. This chart supplies neither an NLB class nor an Ingress controller. The public endpoint is an AWS DNS name that resolves to public IP addresses, not a fixed IP.
- PostgreSQL uses `emptyDir`. Data is lost when its pod is replaced. After replacement, run a Helm upgrade to create a new migration Job. Use persistent storage or an external database for lasting data. For the bundled database, `POSTGRES_DB`, `POSTGRES_USER` and `POSTGRES_PASSWORD` are first-install settings. Do not change them during a normal Helm upgrade: PostgreSQL keeps its initialized database and user. A change needs a database migration plan or a separately approved fresh lab install. Set `database.enabled=false` and `config.POSTGRES_HOST` for an existing database.
- ConfigMap is not secret storage. The chart rejects `POSTGRES_PASSWORD` and `DJANGO_SECRET_KEY` in `config`. Secret values do not belong in Git, public values files or shared logs. The chart keeps `localhost` in Django's allowed hosts for readiness checks.
- The app comes from HW4. Its response now says `Django is running on Kubernetes.` because this chart serves Django directly. The Dockerfile uses numeric UID/GID 10001 so Kubernetes can verify its non-root user. The default Docker command remains usable; the chart overrides it for separate web and migration workloads.
- DynamoDB locking is kept because the rubric requires it. The bucket key is declared as `bucket = ""` in `backend.tf` and supplied through private `backend.hcl`. This is partial backend configuration.
- Ingress, TLS and cert-manager are optional and are outside this implementation.

## Versions and local checks

Tested in Ubuntu 24.04.4 LTS ARM64 with Terraform 1.17.2, AWS provider 6.74.0, Helm 4.3.2, kubectl 1.37.3 and PyYAML 6.0.1. Terraform permits `>= 1.7, < 2.0` because provider mocking needs 1.7+. Only the listed version was tested. The provider lock file is included.

Helm and kubectl are in `$HOME/.local/bin`. The existing Terraform CLI is in `$HOME/hw5-tools`. Python 3 and PyYAML are needed for chart tests.

Run inside the course VM, from `lesson-7/`:

```bash
export PATH="$HOME/hw5-tools:$HOME/.local/bin:$PATH"
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null
export AWS_EC2_METADATA_DISABLED=true KUBECONFIG=/dev/null
unset AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
terraform test
helm lint charts/django-app --strict
helm template hw7 charts/django-app --namespace hw7-test --kube-version 1.37.0
python3 -m unittest discover -s tests -p 'test_*.py' -v
```

In this VM, initialization reused the existing verified provider mirror with `-plugin-dir="$HOME/hw5-source/.terraform/providers" -lockfile=readonly`. A fresh environment can use the normal initialization command above to download the pinned provider.

These tests do not access AWS. They verify configuration, access guards, module wiring, Service selectors and ports, Secret/ConfigMap references, migration commands and HPA settings. Tests also cover HPA off, an external database, short and long separate release names, readiness host changes and invalid settings. The OpenAPI checks verify structure only, not server admission. These local checks do not prove cloud permissions, scheduling, public HTTP or real scaling.

Before the first AWS attempt, the original ARM64 image was checked with:

```bash
sudo docker build --platform linux/arm64 -t goit-hw7-django:local app
sudo docker run --rm --network none --read-only --tmpfs /tmp \
  -e DJANGO_SECRET_KEY=local-check-not-a-real-secret \
  -e POSTGRES_DB=course_db -e POSTGRES_USER=course_user \
  -e POSTGRES_PASSWORD=local-check-only \
  goit-hw7-django:local python manage.py check
```

The values above are dummy inputs for an offline system check. No database connection or Django database test suite was run by that command.

## Later AWS deployment, only after separate approval

Do not run this section before the exact resource plan, cost limit, duration and cleanup scope are approved. Local setup approval does not authorize cloud creation, plan upgrades, publication or submission. Start a new shell for real AWS use; do not keep the empty AWS config variables used by local tests.

1. Use the personal `devops-course` profile. If the session has expired, complete sign-in yourself. Confirm the account, credits, Region, EKS 1.37, instance availability, Free Tier eligibility of both the instance type and AMI, add-on schema and any existing course resources. Confirm that the profile identity used by kubectl matches `admin_principal_arn`. If resources or state from another run exist, stop and review ownership before continuing. The template account ID `000000000000` and IP `203.0.113.10/32` are examples only.
2. Copy `terraform.tfvars.example` to private `terraform.tfvars` and `backend.hcl.example` to private `backend.hcl`. Replace the account ID, unique bucket name, permanent IAM principal ARN and public IP. Use the same bucket name in both files.
3. Bootstrap the backend with local state. The target is used only for this first backend setup. Review each saved plan before applying it.

```bash
set -euo pipefail
export AWS_PROFILE=devops-course
mv backend.tf backend.tf.disabled
terraform init
terraform plan -target=module.s3_backend -out=bootstrap.tfplan
terraform show bootstrap.tfplan
terraform apply bootstrap.tfplan
mv backend.tf.disabled backend.tf
terraform init -migrate-state -backend-config=backend.hcl
terraform state list
terraform plan -out=lesson-7.tfplan
terraform show lesson-7.tfplan
terraform apply lesson-7.tfplan
```

Confirm state migration when asked. Do not continue if a plan changes resources outside the approved lab.

4. Build an x86 image in Ubuntu and upload it. The course VM is ARM64, so use a Docker container builder with bundled QEMU emulation. No emulator package is installed on the Mac or Ubuntu host. Use a new tag for each changed build because ECR tags are immutable.

```bash
HW7_ECR_URL="$(terraform output -raw ecr_repository_url)"
HW7_IMAGE_TAG=hw7-v1
sudo docker buildx inspect hw7-amd64 >/dev/null 2>&1 || \
  sudo docker buildx create --name hw7-amd64 --driver docker-container --bootstrap
sudo docker buildx build --builder hw7-amd64 --platform linux/amd64 \
  --load -t "$HW7_ECR_URL:$HW7_IMAGE_TAG" app
aws ecr get-login-password --region eu-north-1 | \
  sudo docker login --username AWS --password-stdin "${HW7_ECR_URL%/*}"
sudo docker push "$HW7_ECR_URL:$HW7_IMAGE_TAG"
```

5. Connect to the cluster and create a private Secret. Use a kubeconfig stored only in this lab directory. By default, kubectl uses the effective identity of `devops-course`; it must be the named cluster administrator. If a different admin role is used and the profile may assume it, add `--role-arn` with that role ARN to `update-kubeconfig`. A file being created successfully does not prove Kubernetes access.

Create a new dedicated `hw7` namespace. Stop if it already exists; this procedure must not adopt or later delete a shared namespace. Record its UID and ownership in the private run log. Run these commands in the same shell with `set -euo pipefail`:

```bash
aws eks update-kubeconfig --name "$(terraform output -raw cluster_name)" \
  --region eu-north-1 --profile devops-course --kubeconfig ./kubeconfig
export KUBECONFIG="$PWD/kubeconfig"
kubectl get nodes
kubectl create namespace hw7
umask 077
test ! -e .env.secrets
printf 'DJANGO_SECRET_KEY=%s\nPOSTGRES_PASSWORD=%s\n' \
  "$(openssl rand -hex 32)" "$(openssl rand -hex 32)" > .env.secrets
kubectl -n hw7 create secret generic django-app-secrets \
  --from-env-file=.env.secrets --dry-run=client -o yaml | kubectl apply -f -
```

Generate `.env.secrets` once for a fresh lab. Do not replace it on a running database without a password-rotation plan. The Secret is outside the Helm release and must be removed separately during approved cleanup.

6. Put the real image URL in private Helm values and install the release.

```bash
printf 'image:\n  repository: "%s"\n  tag: "%s"\n' \
  "$HW7_ECR_URL" "$HW7_IMAGE_TAG" > values.local.yaml
helm upgrade --install django charts/django-app --namespace hw7 \
  --values values.local.yaml --wait --wait-for-jobs --timeout 10m
kubectl -n hw7 get deployments,services,hpa,jobs
kubectl -n hw7 top pods
```

The default repository in `values.yaml` contains an example account. Replace it before installing. A later ConfigMap change triggers a web rollout. After changing an existing Secret, restart the web Deployment explicitly; Secret changes alone do not restart pods.

## Live acceptance checks

- Verify a Ready x86 worker, healthy system pods and working Metrics Server.
- Verify ECR contains the uploaded image and that web pods pull that exact tag or digest.
- Wait for the migration Job to complete and confirm web and database pods are Ready.
- Inspect ConfigMap and the web environment without printing secret values.
- Read the public hostname from Service `django-django-app` and call its HTTP endpoint. Expect:

```json
{"message": "Django is running on Kubernetes.", "database": "course_db"}
```

- Run bounded load only against this lab endpoint. Record CPU metrics and an actual increase in web replicas, within 2-6. After stopping the load, verify the count returns to 2. HPA YAML alone does not complete this check.
- Run a no-change Terraform plan after deployment. Record resource IDs privately for cleanup.

These checks passed during the AWS run. [Measured results and HPA chart](evidence/aws-verification.md) record the exact outcomes and the initial client-error limit. The configured HPA cap was six; the bounded loads reached four and three Ready web pods.

## Cleanup after the approved cloud run

Remove the application before EKS so the Service controller can delete its load balancer:

```bash
helm uninstall django --namespace hw7 --wait --timeout 10m
```

Confirm that the recorded lab load balancer and its related resources are gone in AWS. Before deleting the namespace, confirm its UID matches the private record from this run and that no unrelated resources were added. Stop on a mismatch or unexpected resources. Then remove only the Secret and dedicated namespace created for this lab:

```bash
kubectl -n hw7 delete secret django-app-secrets
kubectl delete namespace hw7
```

Remove the uploaded image only from the approved lab ECR repository after reviewing its digest. The repository does not use `force_delete`. Keep the state backend available until migration back to local storage:

```bash
mv backend.tf backend.tf.disabled
terraform init -migrate-state
terraform state list
test -s terraform.tfstate
terraform plan -destroy -out=destroy.tfplan
terraform show destroy.tfplan
terraform apply destroy.tfplan
mv backend.tf.disabled backend.tf
```

Review the exact destroy plan before applying it. The disposable state bucket uses `force_destroy = true`, so it can delete its own object versions after state migration. Verify the NAT Gateway, Elastic IP, worker instances, cluster, load balancer, ECR repository, state bucket and lock table are removed. Keep private state and logs outside Git and shared ZIPs.

## References

- [Terraform S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3)
- [AWS provider 6.74.0 EKS cluster](https://github.com/hashicorp/terraform-provider-aws/blob/v6.74.0/website/docs/r/eks_cluster.html.markdown)
- [AWS EKS kubeconfig and authentication](https://docs.aws.amazon.com/eks/latest/userguide/create-kubeconfig.html)
- [PostgreSQL image initialization](https://github.com/docker-library/docs/blob/master/postgres/README.md#environment-variables)
- [AWS EKS node roles](https://docs.aws.amazon.com/eks/latest/userguide/create-node-role.html)
- [AWS EKS version support](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html)
- [AWS EKS load balancing](https://docs.aws.amazon.com/eks/latest/userguide/network-load-balancing.html)
- [AWS EKS Metrics Server](https://docs.aws.amazon.com/eks/latest/userguide/metrics-server.html)
- [Kubernetes ConfigMaps](https://kubernetes.io/docs/concepts/configuration/configmap/)
- [Kubernetes HPA](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/)
- [Helm templates](https://helm.sh/docs/chart_template_guide/getting_started/)
