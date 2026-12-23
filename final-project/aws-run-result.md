# First AWS run result

Run date: 23 December 2026. Region: `eu-north-1`. Course account: `…5248`.

The run started at 18:29:53 UTC. Cleanup was confirmed at 19:16:40 UTC. Total time, including cleanup, was 46 minutes 47 seconds. AWS reported `FREE / ACTIVE` after cleanup. The credit balance still showed $158.96. The final cost is not available yet.

## Live checks

| Check | Result |
| --- | --- |
| Jenkins and GitOps | JCasC created `course-final-django` and `gitops-writer`. Both builds passed and published tags `1-e386ba2c64ab` and `2-e386ba2c64ab` to ECR. Both builds used the same source revision. |
| Argo CD | Both GitOps revisions reached `Synced` and `Healthy`. The migration Job passed on each revision. |
| Django and RDS | Public HTTP returned 200. Django read and wrote a test row over TLS in PostgreSQL `course_db`. The test used a temporary table. |
| Monitoring | Prometheus returned live Deployment and HPA metrics. The Grafana data source passed its health check. The Django scaling dashboard was present. |
| Load and HPA | Ready replicas grew from 2 to 4. Peak CPU was 82%. Of 8,555 HTTP requests, 8,540 met the test checks. The cause of the 15 other requests was not confirmed. |

[First GitOps revision](https://github.com/diagnosel/goit-devops-final-gitops/commit/0b80e2846dbae396ffe8101b157e6d93466eac9b) and [second GitOps revision](https://github.com/diagnosel/goit-devops-final-gitops/commit/5789cbc22eabff2ff760d5a87798f1a6ae1905c9).

## Saved output

These files were copied from the run. Long HTTP and Terraform logs are not included.

- [First build check](evidence/runtime-first.log) and [second build check](evidence/runtime-second.log): Jenkins, Argo CD, RDS and monitoring checks. The second file also has the public HTTP check and the load summary.
- [Load samples](evidence/load-evidence.json): HPA replicas and CPU during the load.
- [Monitoring check](evidence/monitoring-live.json): Prometheus series, Grafana data source and dashboard.
- [Cleanup steps](evidence/cleanup-summary.log) and [AWS resource counts after cleanup](evidence/cleanup-verification.log).

Both builds were started by hand in Jenkins and used the same source revision. The run did not test a code change or the automatic SCM trigger. The saved output has no screenshots.

## Recovery during the run

The AWS CLI login refresh failed after backend creation. Renewing the session and using the CLI as the Terraform credential process restored access. The first platform apply failed because the profile named in kubeconfig was missing from the private Terraform configuration. Adding the profile and reapplying in the same cluster resolved it.

Argo CD started its first migration with the chart's placeholder image. Once Jenkins published the real image, the stale sync was stopped. Argo CD then synced the new GitOps revision. The second promotion synced on its own.

## Cleanup

The platform state and infrastructure state were empty before backend deletion. The local bootstrap state was empty after backend deletion. Terraform removed 6 platform objects, 45 infrastructure objects and 6 backend objects.

Independent AWS checks found zero matches in all 20 cleanup groups. These include the EKS cluster, worker group resources, EC2 instances and volumes, RDS and backups, managed RDS secret, ECR, load balancer, NAT and public IPv4, VPC and network interfaces, IAM roles, S3 and DynamoDB. The temporary GitOps token was revoked and its local input file was removed.
