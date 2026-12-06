# AWS verification for HW7

Status: live checks and cleanup passed. Independent AWS checks completed at 2026-12-06T21:52:51.545896+00:00. The full resource session took about 1 hour 56 minutes, within the approved three-hour limit.

The first HTTP load recorded 22 client failures out of 5,141 requests. The helper did not save their types, so their cause is unknown. The repeat saved error details and completed 3,500 requests with no failures. This repeat does not establish the cause of the earlier failures.

## Live checks

| Check | Observed result |
| --- | --- |
| Region and cluster | EKS 1.37 in eu-north-1, standard support |
| Worker | One private c7i-flex.large, x86, 2 vCPU, 4 GiB RAM |
| Root storage | One 20 GiB gp3 volume |
| Image | Private ECR image hw7-v2, built for linux/amd64 |
| Helm | Release django in a new hw7 namespace, revision 2 |
| Database | PostgreSQL ready; migration Jobs completed |
| Public HTTP | HTTP 200 through a Classic Load Balancer; DNS resolved to public IPv4 addresses |
| Response | Django is running on Kubernetes.; database course_db |
| ConfigMap | POSTGRES_HOST, POSTGRES_DB and DJANGO_DEBUG matched the running web environment |
| Django tests | Both tests passed with a real PostgreSQL test database; the test database was removed |
| Runtime | UID 10001, x86_64, read-only root filesystem, control socket disabled |
| Terraform | No planned changes across all 39 managed objects after deployment |

Observed JSON response:

```json
{"message": "Django is running on Kubernetes.", "database": "course_db"}
```

Image digest:

```text
sha256:c4f05f89299b886991815c332b8b908bb342cc3dc1091e4cc08f4a974b4f3fe0
```

## Actual HPA behavior

CPU request per web pod was `100m`. The HPA target was 70%, with a minimum of 2 pods and a maximum of 6. CPU percentages below are relative to that request.

| Run | HTTP load | Valid responses | Client failures | Highest CPU | Ready pods | Final Ready pods |
| --- | --- | --- | --- | --- | --- | --- |
| First run | 180 seconds, 20 clients | 5,119 | 22, types not recorded | 90% | 2 to 4 | 2 |
| Repeat with error details | 120 seconds, 20 clients | 3,500 | 0 | 90% | 2 to 3 | 2 |

Both runs showed real increases in Ready pods and a return to two after the load ended. The six-pod cap was configured but was not reached by these bounded loads. The controller kept extra pods for several minutes after CPU fell.

![Observed CPU and Ready pod counts](hpa-scaling.png)

[Raw HPA observations](hpa-observations.json) contain the measured samples used by the chart.

## Changes after live checks

1. AWS rejected the original t4g.medium worker because it was not eligible for this account Free plan. No worker launched. The first attempt reached an active control plane and uploaded an image. All 38 objects from that attempt and its owned child resources were later removed and checked independently.
2. The worker changed to one c7i-flex.large with the same CPU and memory. The worker type and the public EKS AL2023 x86 AMI were checked as Free Tier eligible. Image platform and the chart node selector changed together. No account plan upgrade was made.
3. Gunicorn 27.0.1 tried to create its control socket under /home/app/.gunicorn on the read-only filesystem. Its supported `--no-control-socket` option removed that startup error. The root filesystem stayed read-only and the process stayed non-root. This change is separate from the unknown cause of the initial HTTP client failures.
4. Four HTTP 500 log records during the first installation came from kube-probe while PostgreSQL was starting. All web pods later became Ready, with no restarts. The current web pods had no ERROR or traceback records after the Gunicorn change.

## Local checks

Terraform formatting and validation passed. All 7 mocked Terraform runs and all 12 chart tests passed for the x86 configuration. Helm strict lint passed with only the optional icon note. After the Gunicorn chart change, strict lint and all 12 chart tests passed again. The x86 image built through an official Docker container builder. BuildKit checks confirmed Django system checks, x86_64 and UID 10001.

The course Ubuntu VM is ARM64. Direct x86 docker run in that VM returned exec format error. BuildKit used its bundled emulation for build checks; live runtime checks ran natively on the AWS x86 worker. No emulator package was installed on the Mac or Ubuntu host.

## Changed files

- `modules/eks/eks.tf`: eligible worker type and x86 AMI.
- `charts/django-app/values.yaml`: amd64 node selector.
- `charts/django-app/templates/deployment.yaml`: disable the unused Gunicorn control socket.
- `tests/lab.tftest.hcl` and `tests/test_chart.py`: match the x86 deployment.
- The root and lesson README files: current setup, commands and actual results.
- `evidence/aws-verification.md`, `evidence/hpa-scaling.png` and `evidence/hpa-observations.json`: this record and measured HPA data.

## Delivery limits

The database uses emptyDir and is temporary. One worker and one NAT are used for a short course lab. Ingress, TLS and cert-manager are outside this homework run. Private account IDs, credentials, state, kubeconfig and secrets are excluded from these evidence files and the submission ZIP.

Sources: [EC2 Free Tier eligibility](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-free-tier-usage.html), [Docker multi-platform builds](https://docs.docker.com/build/building/multi-platform/), [Kubernetes HPA](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/), [EKS cleanup order](https://docs.aws.amazon.com/eks/latest/userguide/delete-cluster.html).

## Cleanup result

- Helm release, Classic Load Balancer, related interfaces, private Secret, namespace and ECR image were removed before cluster deletion.
- State was migrated from S3 to local storage and matched to its private backup before destroy.
- The reviewed destroy plan removed exactly 39 managed objects. The first partial attempt had already removed 38 objects. The two sets did not overlap.
- Terraform state is empty. Independent AWS checks confirmed absence or deleted status for the cluster, node group, EC2 worker, Auto Scaling group, launch template, root EBS volume, NAT, Elastic IP, VPC, interfaces, security groups, ECR repository, state bucket, DynamoDB table, custom roles and instance profile.
- Shared AWS-managed service-linked roles were kept as planned.
- Private state, credentials, account inputs, kubeconfig, secrets and private logs stay outside Git and the submission ZIP.

The public endpoint was removed during cleanup. Recreate the lab to use the application again.
