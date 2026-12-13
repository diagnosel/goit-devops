# HW8-9 AWS verification

**PASS. Two automatic Jenkins-to-Argo CD deployments passed. All run-owned AWS resources were removed.**

Run date: 13 December 2026. Region: `eu-north-1`. Start: `2026-12-13T11:47:43.783225+00:00`. Independent cleanup check: `2026-12-13T12:56:54.004622+00:00`. Total time: 69.17 minutes, including cleanup. Approved limits: $4 in credits and four hours.

The account was `FREE / ACTIVE` before and after the run. No Paid plan change was made. Credit observations stay in the private course note. Billing is delayed, so this record does not claim a final cost. The four-hour model with reserves was $3.37. Observed NAT processing was 3.2118 GB, below the 10 GB allowance. The recorded resource counts stayed within the plan.

## Deployment results

Both builds started with `Started by an SCM change`. No Build Now action was used for these two builds. Argo CD used automatic sync.

| Cycle | Build | Source | ECR tag | GitOps commit | Argo CD | HTTP | PostgreSQL tests |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 2 | `d6c7aaf` | `2-d6c7aafefd3d` | [`e4fab45`](https://github.com/diagnosel/goit-devops-gitops/commit/e4fab45e0bc3c87cd236b7977bdc9b6975ee4bed) | Synced / Healthy | 200 | 2 passed |
| 2 | 3 | `0df2f80` | `3-0df2f80b5125` | [`778d9d3`](https://github.com/diagnosel/goit-devops-gitops/commit/778d9d386ba3cdd467e6303dcfd385f7a4680d89) | Synced / Healthy | 200 | 2 passed |

Both migration hooks succeeded. The first HTTP response was `Django is running on Kubernetes.`. The second response was `Django is running on Kubernetes. Release 2.`. Both responses returned database `course_db`. See [exact tags, digests and results](aws-verification.json).

Jenkins used the Kubernetes `jenkins-agent` service account. The agent ran Git, Python, AWS CLI, Kaniko and JNLP. AWS access used EKS Pod Identity. The GitOps token could write only to the separate GitOps repository. Its owner revoked it after the builds.

## Cleanup proof

The Jenkins job was disabled before cleanup. The Django Application, Service and namespace were removed while EKS was running. The recorded Classic Load Balancer was confirmed absent. Platform destruction removed all four Terraform resources. The Jenkins PVC and exact encrypted 8 GiB gp3 disk were confirmed absent before EBS CSI was removed.

The three recorded image digests were deleted, including the image from the failed first build. ECR was confirmed empty. Infrastructure state was backed up and moved from S3 to local storage. All 46 managed IDs matched the manifest before the reviewed destroy plan ran. The state bucket contained only this run's state.

Independent cleanup checks passed: 47 checks, using AWS APIs and both current state files. They covered EKS, workers, ASG, launch template, all three EBS disks, snapshots, load balancer, NAT, EIP, VPC, internet gateway, recorded ENIs and security groups, ECR, S3, DynamoDB and all four IAM roles. Both current Terraform states contain zero managed resources. A deleted NAT status and terminated EC2 status were accepted only with separate disk and network checks. Access errors were not accepted as absence proof.

## Corrections verified during the run

- Jenkins initially failed because a generated ConfigMap name contained an underscore. The key now uses `course-environment`. A new test renders the real Terraform values through the pinned Helm chart. The corrected ConfigMaps passed Kubernetes server dry-run and the live install. See [Kubernetes name rules](https://kubernetes.io/docs/concepts/overview/working-with-objects/names/).
- Build 1 pushed an image but failed to run Git askpass. The helper now has a direct path and Git mode `100755`. A real `git credential fill` check and a fresh Linux checkout passed. Builds 2 and 3 then pushed successfully. See [Git askpass behavior](https://git-scm.com/docs/git).
- The bootstrap chart used an example image. Its migration retries delayed the first real sync. The new GitOps revision then deployed automatically. The second deployment completed through normal SCM and Argo CD polling.

The final local suite passed 14 Terraform mock tests, 26 Python tests and strict lint for two Helm charts. Mock checks are separate from the AWS results above. The original `lesson-7` directory is unchanged. Release 2 changes only the new homework response and its matching test.

Private state, kubeconfig, credentials and raw logs are excluded from Git and the submission ZIP. No LMS submission was made.
