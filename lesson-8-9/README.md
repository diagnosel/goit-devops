# Homework 8-9: Jenkins and Argo CD

Implementation and verified AWS run for [the GoIT assignment](https://www.edu.goit.global/uk/learn/28179789/32217374/39470477/homework).

Status: two automatic Jenkins-to-Argo CD deployments passed. Both returned HTTP 200, passed PostgreSQL tests and completed their migration hooks. All run-owned AWS resources were removed. The source and separate [GitOps chart](https://github.com/diagnosel/goit-devops-gitops) are published. See [runtime and cleanup evidence](evidence/aws-verification.md). No LMS submission was made.

The approved [AWS run and cleanup plan](aws-run-plan.md) allowed $4 in credits and four hours including cleanup. The run took 69.17 minutes. The account stayed `FREE / ACTIVE`. The four-hour cost model with reserves was $3.37; final billing is delayed. Independent cleanup passed 47 checks. The temporary GitOps token was revoked by its owner.

## Flow

```mermaid
flowchart LR
    Source[Application Git repository] -->|SCM polling| Jenkins[Jenkins]
    Terraform[Terraform] --> Infrastructure[EKS, ECR, VPC, S3]
    Terraform --> Platform[Helm: Jenkins and Argo CD]
    Jenkins --> Agent[Kubernetes Agent: Git, AWS CLI, Python, Kaniko]
    Agent -->|Build and push| ECR[Amazon ECR]
    Agent -->|Commit image tag to main| GitOps[Separate GitOps repository]
    GitOps -->|Automatic sync| Argo[Argo CD]
    Argo --> Database[Config and database]
    Database --> Migration[Migration sync hook]
    Migration --> Web[Django Deployment]
    ECR --> Web
```

Jenkins builds the image. It does not deploy to Kubernetes. Argo CD reads the chart from the separate GitOps repository and deploys it. After the first job run, SCM polling checks the application branch every five minutes. Argo CD uses its normal Git polling.

## Files

```text
lesson-8-9/
  main.tf, backend.tf, variables.tf, outputs.tf, versions.tf
  modules/
    s3-backend/, vpc/, ecr/, eks/
    jenkins/                Helm release and Jenkins settings
    argo_cd/                Helm release and Application chart
  platform/                 Separate Terraform root for cluster software
  app/                      Django app and Dockerfile from HW7
  Jenkinsfile
  ci/                       Agent pod, image update and Git push helpers
  gitops-repo/              Base content for the separate GitOps repository
    charts/django-app/
  tests/
```

The original `lesson-7` directory is unchanged. This homework uses new `lesson-8-9` resource names and its own state.

Differences from the course example:

- The Helm providers are in `platform`, not the infrastructure root. The EKS cluster must exist before a Helm provider can connect. This also keeps the destroy order clear.
- The Django chart is under `gitops-repo/charts`, ready to become `charts/django-app` in the second repository. The assignment requires Jenkins to update another repository.
- The Argo CD Terraform file is `argo_cd.tf`. The course example calls it `jenkins.tf` and keeps a Jenkins comment under the Argo CD module.
- The Application chart also creates an AppProject. It allows only the selected repository and the Django namespace.
- PostgreSQL and a migration Job support the existing Django app. The database is temporary and uses `emptyDir`. Losing its pod loses its data. Use this setup only for the course lab.
- The configuration uses two x86 workers to leave room for Jenkins, Argo CD and build pods. A future cloud run needs a new cost plan. The HW7 budget does not cover it.
- Jenkins URLs are passed through Terraform JCasC configuration. They are not build parameters. Scheduled builds use the same values as Argo CD.
- The second live cycle changes the response to `Release 2`. This makes the automatic deployment visible through HTTP. Its matching Django test checks the new response.
- The four top-level Jenkins plugins are pinned. Their dependencies use the latest compatible versions. Minimum dependency versions produced security warnings during the local plugin check.

## Versions

| Component | Selected version |
| --- | --- |
| Terraform | Minimum 1.7, below 2.0; 1.7 is needed for provider mocks in tests |
| AWS provider | 6.74.0, inherited from HW7 |
| Helm provider | 3.3.0 |
| Kubernetes provider | 2.38.0 |
| Jenkins chart | 5.15.9, app 2.580.3 |
| Argo CD chart | 10.20.9, app 3.6.6 |
| Kubernetes target | 1.37, inherited from HW7; confirm EKS support before a cloud run |
| Build tool | Kaniko v1.23.2-debug, as required by the course |
| Test runtime | Python 3.12 and PyYAML |

The tested tool versions and results are in `evidence/local-verification.md`. The version range is a configuration requirement, not a claim that every version was tested.

The original Kaniko project is archived. The selected image is an unmaintained course dependency. Review its availability and security before a real run. The supported source fork does not publish free binary images. This local work keeps Kaniko to meet the rubric.

## Local checks without AWS

Run in the isolated Ubuntu course VM with Terraform, Helm, Git, Python 3.12 and PyYAML available:

```bash
cd lesson-8-9
sh ci/verify.sh
```

`terraform init -backend=false` downloads providers but does not connect to the S3 backend. Every test provider is mocked. `command = apply` inside a test uses those mocks. Do not replace this command with a real `terraform apply`.

To test the pinned upstream charts too:

```bash
export COURSE_CHART_CACHE="$(mktemp -d)"
helm pull jenkins --repo https://charts.jenkins.io --version 5.15.9 \
  --untar --untardir "$COURSE_CHART_CACHE"
helm pull argo-cd --repo https://argoproj.github.io/argo-helm --version 10.20.9 \
  --untar --untardir "$COURSE_CHART_CACHE"
sh ci/verify.sh
```

Without `COURSE_CHART_CACHE`, the two upstream-chart tests are skipped and reported as skipped. Tests for the chart, values update and local Git push still run.

The update tests use real temporary YAML files. Git push tests use local bare repositories. They check a successful `main` update, a repeated no-change run and rejection when another writer advances `main`. They never contact GitHub.

## Future cloud setup, only after separate approval

These commands describe the verified lab procedure. A new run needs its own approved account, region, resource scope, cost limit and cleanup plan. Confirm the `diagnosel` GitHub account before any repository write. Review images and EKS add-on versions. Do not use work infrastructure. The completed run used a private `credential_process` profile to share temporary AWS CLI login credentials with Terraform. See the [AWS CLI guide](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sign-in.html).

1. Publish the application branch as `lesson-8-9` after approval. Create a separate public repository owned by `diagnosel`, on `main`, containing only the contents of `gitops-repo`. Its chart path must be `charts/django-app`.
2. Copy `terraform.tfvars.example` to ignored `terraform.tfvars`. Set the course account, permanent IAM administrator ARN, allowed public `/32` address and unique state bucket. The region is `eu-north-1`.
3. Bootstrap the state backend with local state:

```bash
mv backend.tf backend.tf.disabled
terraform init
terraform plan -target=module.s3_backend -out=backend.tfplan
terraform apply backend.tfplan
```

The target is used only for the first backend setup. It creates the private, encrypted, versioned S3 bucket and DynamoDB lock table. Copy `backend.hcl.example` to ignored `backend.hcl`. Set its `bucket` to the bucket just created and replace `allowed_account_ids` with the same approved account ID used in `terraform.tfvars`.

```bash
mv backend.tf.disabled backend.tf
terraform init -migrate-state -backend-config=backend.hcl
terraform plan -out=infra.tfplan
terraform apply infra.tfplan
terraform output ecr_repository_url
```

This creates the network, ECR, EKS, two workers, Pod Identity Agent, Metrics Server and EBS CSI driver. The build identity can push only to this ECR repository. ECR authorization requires a wildcard resource for `GetAuthorizationToken`; upload actions are scoped to the repository ARN.

4. Create a dedicated kubeconfig with the approved AWS profile. Use the `kubeconfig_command` output. Set `KUBECONFIG` to its absolute path. Read `kubectl config current-context` and confirm the expected cluster and account before any cluster write.
5. Create only the dedicated `django` namespace and its `django-app-secrets` Secret. The Secret must contain `DJANGO_SECRET_KEY` and `POSTGRES_PASSWORD`. Use a private local file and `kubectl create secret generic django-app-secrets --from-env-file=... -n django`. Do not put passwords in ConfigMap, Git, Terraform variables or screenshots. Remove the private input file after use.
6. In `platform`, create ignored `terraform.tfvars` with the absolute `kubeconfig_path`, exact `kube_context`, `ecr_repository_url` output and actual `gitops_repo_url`. The GitOps URL must be a separate public HTTPS repository under `diagnosel`.

```bash
terraform -chdir=platform init
terraform -chdir=platform plan -out=platform.tfplan
terraform -chdir=platform apply platform.tfplan
```

The platform creates an encrypted gp3 StorageClass, Jenkins with an 8 GiB volume, Argo CD and the Application. Its state is local and ignored. Keep it private and back it up outside Git. Helm state can contain generated admin credentials.

The base GitOps values have an example account and a bootstrap image tag. Argo CD can show a failed rollout until Jenkins pushes the first real image and updates the values. Initial migration retries can delay that first sync. Do not treat the initial state as a successful deployment. The separate repository now records the tested image tag. Its AWS repository and images were deleted during cleanup, so a new run must build new images.

## Jenkins job

Use the dedicated kubeconfig. Start the Jenkins port-forward in a separate terminal:

```bash
kubectl -n jenkins port-forward service/jenkins 8080:8080 --address 127.0.0.1
```

Open `http://127.0.0.1:8080`. Retrieve the generated administrator password privately from the `jenkins` Secret, key `jenkins-admin-password`. Do not save the password in evidence.

1. Add a username/password credential with ID `gitops-writer`. Use the `diagnosel` username and a token that can write contents only to the chosen GitOps repository. Keep its `main` branch rules compatible with this course bot. Do not disable protections on unrelated repositories.
2. Create a Pipeline job named `django-course`. Select **Pipeline script from SCM**, Git repository `https://github.com/diagnosel/goit-devops.git`, branch `*/lesson-8-9`, script path `lesson-8-9/Jenkinsfile`.
3. Run the job once. It reads the registry and GitOps URL from the Terraform-managed Jenkins configuration. Later source commits trigger SCM polling. Only one build runs at a time.
4. Check all four stages: input check, ECR authentication, image build/push and values update. The tag contains the build number and source commit prefix. Kaniko does not need a Docker socket or privileged Docker daemon.
5. Check ECR for that exact tag. Check the GitOps `main` commit and both `image.repository` and `image.tag` in `charts/django-app/values.yaml`.

AWS CLI gets short-lived credentials through EKS Pod Identity. It writes the ECR login to a memory-backed pod volume. Only the AWS CLI and Kaniko containers mount that volume. The pipeline removes the login after the run. Git credentials use an askpass helper and are never part of the Git URL.

Keep `ci/git_askpass.sh` executable in Git with mode `100755`. Git calls the helper directly. Its path must not contain a `sh ` command prefix.

If another writer changes `main`, push fails without force. Inspect the remote change and rerun the job from a fresh agent. An already pushed ECR image may remain after this failure. Do not move an immutable tag to another image.

## Argo CD result

```bash
kubectl -n argocd port-forward service/argocd-server 8443:443 --address 127.0.0.1
kubectl -n argocd get application django
kubectl -n django get deployments,pods,services,hpa
```

Argo CD keeps HTTPS enabled. Retrieve its initial admin password privately from `argocd-initial-admin-secret`. Use an approved certificate or a trusted CLI connection. Do not bypass a browser security warning automatically.

Confirm `Synced` and `Healthy`. Check the sync revision equals the GitOps commit. Check the web Deployment image equals the ECR tag. ConfigMap and the database are wave `-2`. The migration Job is a `Sync` hook in wave `-1`. Web resources follow in wave `0`. The hook runs again for a later image update and stops deployment when migrations fail.

Verify Django through the LoadBalancer URL, run its database tests, then make a small approved app change and check the full automatic path again. A rendered chart or passing mock test does not prove these runtime checks.

## Cleanup after an approved cloud run

Use the dedicated kubeconfig and confirm the course account and context again. Back up any needed Jenkins data first. The database is disposable.

1. Disable the course Jenkins job and confirm that no build is running. Remove the Django Application before deleting its workloads, so automatic sync cannot recreate them. This chart has no Application deletion finalizer.
2. Delete the Django LoadBalancer Service and dedicated `django` namespace. Wait for the exact recorded cloud load balancer to disappear while EKS is still running.
3. Destroy `platform` while the cluster is reachable. This removes all three Helm releases and the StorageClass. Jenkins PVC deletion uses reclaim policy `Delete`. Confirm the PVC and its exact EBS volume are gone before removing EBS CSI.
4. After approval, remove only this lab's ECR images and confirm the repository is empty. The repository does not allow forced deletion. Do this before planning infrastructure destruction. Move infrastructure state back to local before destroying the S3 backend:

```bash
mv backend.tf backend.tf.disabled
terraform init -migrate-state
terraform plan -destroy -out=destroy.tfplan
terraform apply destroy.tfplan
```

The state bucket has `force_destroy = true` for this disposable lab. It must contain only this lab's state. Confirm local state migration before applying destruction. Restore `backend.tf` after cleanup. Keep private state and saved plans outside the submission archive.

5. Check that no lab cluster, node groups, EBS volumes, load balancer, NAT gateway, elastic IP, ECR repository, S3 bucket or DynamoDB table remains. Record the result.

## Submission

The `lesson-8-9` branch and runtime evidence are ready for submission. Submit its link and `lesson-8-9_<ПІБ>.zip` only after LMS submission approval. Include the source, base GitOps content, README and safe evidence. Exclude `.git`, `.terraform`, state, saved plans, real variable files, kubeconfig, passwords and private logs. No LMS submission was made.

## Sources checked

- [Jenkins Kubernetes Agent](https://plugins.jenkins.io/kubernetes/)
- [Jenkins Pipeline syntax](https://www.jenkins.io/doc/book/pipeline/syntax/)
- [Helm provider 3.3.0](https://github.com/hashicorp/terraform-provider-helm/blob/v3.3.0/docs/index.md)
- [Jenkins chart 5.15.9](https://github.com/jenkinsci/helm-charts/releases/tag/jenkins-5.15.9)
- [Argo CD chart 10.20.9](https://github.com/argoproj/argo-helm/releases/tag/argo-cd-10.20.9)
- [Argo CD automatic sync](https://argo-cd.readthedocs.io/en/stable/user-guide/auto_sync/)
- [Argo CD hooks and waves](https://argo-cd.readthedocs.io/en/stable/user-guide/sync-waves/)
- [EKS Pod Identity trust policy](https://docs.aws.amazon.com/eks/latest/userguide/pod-id-role.html)
- [EBS CSI driver](https://docs.aws.amazon.com/eks/latest/userguide/ebs-csi.html)
- [EBS CSI policy V2](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AmazonEBSCSIDriverPolicyV2.html)
- [Original Kaniko status](https://github.com/GoogleContainerTools/kaniko)
- [Maintained Kaniko source](https://github.com/chainguard-dev/kaniko)
