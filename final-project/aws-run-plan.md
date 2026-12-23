# First AWS run

This is the plan written before the run on 23 December 2026. See the [results](aws-run-result.md). To repeat the deployment, use [DEPLOY.md](DEPLOY.md).

This plan covers one run of the DevOps final project in `eu-north-1` (Stockholm). The proposed budget is **USD 6.00 before tax, credits only, for up to 5 hours**. Allow 3 hours 30 minutes for setup and checks and reserve 1 hour 30 minutes for cleanup. Start cleanup earlier if the tests finish or a blocker stops the run. AWS account access, credit balance and authorization for the run still need confirmation.

## Resource names and state

| Resource | Final project value |
| --- | --- |
| Project tag | `final-project` |
| VPC | `final-project-vpc` |
| EKS and managed workers | `final-project-eks` and `final-project-eks-workers` |
| ECR | `final-project-django` |
| RDS | `final-project-db` |
| S3 bucket | `diagnosel-final-project-state-<account-id>-<run-suffix>` |
| DynamoDB | `final-project-locks` |
| S3 object keys | `final-project/infra.tfstate` and `final-project/platform.tfstate` |

The Kubernetes namespaces and Service names belong to the new cluster. The `bootstrap/` root keeps its state locally. It owns the private, versioned, encrypted S3 bucket and the DynamoDB lock table. The other two roots use different keys and the same lock table. The course calls for S3 and DynamoDB. Terraform has deprecated DynamoDB locking, so use the locally tested Terraform version for this run. [Terraform S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3)

## Budget

Public Stockholm rates checked on 23 December 2026. Prices are USD before tax. Figures assume each service could run for all 5 hours. Monthly rates use 720 hours to estimate storage for this short run. No discounts, credits or free allowances are deducted.

| Item | Rate and exposure | Cost |
| --- | --- | ---: |
| EKS 1.37, standard support | 1 cluster × 5 h × $0.10 | $0.5000 |
| EC2 workers | 2 Linux `c7i-flex.large` × 5 h × $0.09077 | $0.9077 |
| Zonal NAT Gateway | 5 h × $0.046 | $0.2300 |
| Django Classic Load Balancer | 5 h × $0.0266 | $0.1330 |
| Public IPv4 | 4 addresses × 5 h × $0.005 | $0.1000 |
| Private RDS PostgreSQL | 1 Single-AZ `db.t4g.micro` × 5 h × $0.016 | $0.0800 |
| Disks, registry and managed secret | 40 GiB worker gp2 at $0.1045, 8 GiB Jenkins gp3 at $0.0836, 20 GiB RDS gp3 at $0.12, 2 GB ECR at $0.10, one secret at $0.40 per month | $0.0545 |
| NAT and load balancer traffic | 12 GB × $0.046 plus 2 GB × $0.0076 | $0.5672 |
| Partial-hour reserve | One extra hour each for NAT, load balancer and RDS | $0.0886 |
| Cross-AZ and internet transfer | Planning allowance | $0.5000 |
| Backend and API requests | S3, DynamoDB and secret reads | $0.1000 |
| RDS burst CPU reserve | Up to 2 vCPUs × 5 h × $0.075 | $0.7500 |
| Cleanup contingency | Slow deletion or a small usage overrun | $0.7500 |
| **Buffered estimate** | | **$4.7610** |
| **Proposed credit limit** | Includes $1.2390 above the estimate | **$6.00** |

The four IPs cover one NAT address and up to three Classic Load Balancer addresses. Check the actual load balancer type and address count. The estimate assumes one cluster, two workers, basic ECR scanning, no paid EKS add-ons and temporary monitoring storage. Check the account's ECR scan mode and Free plan limits. AWS Budgets and credit displays can lag. Use elapsed time and the resource inventory to control the run. If scope or usage exceeds these assumptions, stop new tests and start cleanup.

Regional price lists: [EC2, NAT and disks](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEC2/20261222214950/eu-north-1/index.csv), [load balancer](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AWSELB/current/eu-north-1/index.json), [IPv4](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonVPC/current/eu-north-1/index.json), [RDS](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonRDS/current/eu-north-1/index.json), [ECR](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonECR/current/eu-north-1/index.json). Service pricing: [EKS](https://aws.amazon.com/eks/pricing/), [RDS CPU credits](https://aws.amazon.com/rds/postgresql/pricing/), [Secrets Manager](https://aws.amazon.com/secrets-manager/pricing/).

## Start after approval

1. Publish the source branch and choose the separate GitOps repository before the timed window. Update that repository with the final Django chart. Confirm that its branch and chart path match the Argo CD Application. Keep real credentials outside Git.
2. In the approved course account, confirm the active Free plan, available credits, IAM role, RDS and EKS eligibility, standard support for 1.37 in Stockholm, and quotas. Check that the final resource names are unused. Select a new backend bucket suffix. Record IDs and cleanup ownership as resources appear.
3. In a private run copy, fill in `bootstrap/terraform.tfvars` and the infrastructure `terraform.tfvars`. Initialize `bootstrap/` with local state. Review and apply only its backend plan.
4. Generate the backend settings with `terraform -chdir=bootstrap output -raw backend_config > backend.hcl`. Use `terraform init -backend-config=backend.hcl` for the infrastructure and `terraform -chdir=platform init -backend-config=../backend.hcl` for the platform. Both roots start with empty remote states.
5. Review and apply the infrastructure plan. Set the dedicated kubeconfig context. Create the Kubernetes Secrets for Jenkins, Grafana and Django. Set up the Django database user through an approved client in the VPC. Pass the RDS and ECR outputs into the platform inputs.
6. Review and apply the platform plan. Run the first Jenkins build to push a real image to ECR and update the GitOps chart. Verify Argo CD sync, Django HTTP and RDS migrations. Verify a second commit reaches Django, Prometheus targets are up, Grafana shows live data, and HPA adds replicas under load.

## Cleanup

1. Stop load tests and job triggers. Save the run-owned resource IDs and the last useful evidence. Keep private copies of the two remote states and the local bootstrap state.
2. Prevent Argo CD from recreating Django. Remove the Django LoadBalancer Service and workloads while EKS is reachable. Wait for the load balancer and its service-created network resources to disappear. [EKS deletion order](https://docs.aws.amazon.com/eks/latest/userguide/delete-cluster.html)
3. Review and apply the platform destroy plan. Verify the releases and Jenkins PVC are gone. If a PVC remains, check it belongs to this run before removing it. Verify that EBS CSI deleted the disk before tearing down EKS.
4. Empty only the verified run-owned ECR repository. Review and apply the infrastructure destroy plan. The final RDS instance skips the final snapshot because its data is disposable. Check the RDS instance, retained backups, snapshots and its managed secret after deletion. [RDS deletion](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_DeleteInstance.html)
5. Verify that both remote states contain zero managed resources. Independently check EKS, EC2 workers, disks, load balancer, NAT, IPv4 allocation, VPC, ECR and RDS against the recorded inventory. Wait for pending deletions. A permission error or expired session does not prove absence.
6. Review and apply the bootstrap destroy plan last from its local state. Verify that the dedicated S3 bucket and DynamoDB table are gone. Record cleanup completion and revoke the temporary GitOps token through its owner.

If setup fails partway, use the state and inventory from that attempt. Keep S3 and DynamoDB available until both remote roots are clean. If cleanup takes longer than planned, keep working on cleanup and record the overrun. Keep state backups, kubeconfig and credentials outside Git and the ZIP.
