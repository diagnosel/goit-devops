# HW8-9: proposed AWS run and cleanup

Prepared on 13 December 2026 for the [GoIT homework](https://www.edu.goit.global/uk/learn/28179789/32217374/39470477/homework).

Goal: prove two complete Jenkins-to-Argo CD deployments, save safe evidence and remove the lab resources in the same session.

**Approved scope: credits only, USD 4 before tax, one run, at most 4 hours including cleanup. No Paid plan or card charges. Start cleanup by T+3 hours. Not started.** T0 is the first billable resource creation. Set the real start time and deadlines in UTC and Kyiv time (`Europe/Kiev`) immediately before the run.

The user approved this run and both GitHub publications on 13 December 2026. AWS CLI confirmed an active Free plan and available credits. The source branch and separate GitOps repository are published under `diagnosel`. A scoped Jenkins Git credential remains a prerequisite. Read-only Terraform plans were prepared. No AWS resource, alert, budget, IAM permission or automation was created. No Terraform apply or destroy was run. The private course note tracks current authentication and execution status.

## Current scope

The implementation is in `lesson-8-9`. Its infrastructure and platform use separate Terraform roots. All earlier `lesson-7` resources and state are outside this run.

| Planned item | Count and setting | Ownership and cleanup |
| --- | --- | --- |
| EKS control plane | One, `lesson-8-9-eks`, Kubernetes 1.37, standard support | Infrastructure state |
| Managed worker group | Two `c7i-flex.large`, Linux x86_64, 2 vCPU and 4 GiB each | Node group owns the EC2 instances and worker disks |
| Worker disks | Two 20 GiB root disks | Capture actual volume IDs and types before testing |
| Network | One new VPC, three public and three private subnets, one zonal NAT and one elastic IP | Infrastructure state |
| Public app endpoint | One Classic Load Balancer through the Django Service | Delete the Kubernetes Service while EKS still works |
| Public IPv4 allowance | Four addresses: one NAT and three load balancer addresses | Confirm actual count during the run |
| Jenkins | Helm release in `jenkins`, private ClusterIP Service | Platform state |
| Jenkins data | One encrypted 8 GiB gp3 PVC with reclaim policy `Delete` | Wait for actual EBS deletion before removing EBS CSI |
| Argo CD | Helm release and Application chart in `argocd`, private ClusterIP Service | Platform state |
| Django and PostgreSQL | GitOps-managed resources in `django` | Remove after disabling their Application |
| Images | Private `lesson-8-9-django` ECR, two successful build tags | Remove run-owned images before repository destruction |
| State backend | One new private S3 bucket and `lesson-8-9-locks` DynamoDB table | Move state back to local before deleting the backend |
| IAM and add-ons | Four roles, scoped ECR push, EBS CSI, Metrics Server and Pod Identity Agent | Infrastructure state |

The mocked root inventory contains **46 managed AWS resources**. The platform code defines **4 Terraform resources**, including three Helm releases. EC2 instances, disks, the load balancer, Kubernetes objects and other service-created children are not separate entries in that Terraform count. They still need inventory and cleanup checks. See [offline inventory](evidence/offline-resource-inventory.json).

This is self-managed Argo CD installed through Helm. The plan does not use the separately priced EKS Argo CD capability, EKS Auto Mode, Fargate, a managed database or a paid Marketplace add-on. Jenkins and Argo CD use local port-forward access. Only Django has a public load balancer.

## Budget

Region: `eu-north-1`, Stockholm. Prices were refreshed from AWS public regional price lists on 13 December 2026. Amounts are USD before tax. Credits, free allowances and discounts are not subtracted. Current account credits and account-plan limits were not checked.

| Item | Public unit rate | Model for 4 hours |
| --- | --- | --- |
| EKS standard support | $0.10 per cluster-hour | $0.4000 |
| Two Linux `c7i-flex.large` workers | $0.09077 per worker-hour | $0.7262 |
| One zonal NAT Gateway | $0.046 per gateway-hour | $0.1840 |
| One Classic Load Balancer | $0.0266 per hour | $0.1064 |
| Four public IPv4 addresses | $0.005 per address-hour | $0.0800 |
| Worker disks, 40 GiB total | gp2 estimate: $0.1045 per GB-month | $0.0232 |
| Jenkins disk, 8 GiB | gp3: $0.0836 per GB-month | $0.0037 |
| **Baseline** | **About $0.3809/hour** | **$1.5235** |
| NAT processing | Up to 10 GB at $0.046/GB | $0.4600 |
| Load balancer processing | Up to 2 GB at $0.0076/GB | $0.0152 |
| Cross-AZ and internet transfer | Planning allowance, not a quoted unit rate | $0.5000 |
| S3 and DynamoDB | Small state files and lock requests | $0.0500 |
| ECR image storage | 2 GB at $0.10/GB-month, held for 4 hours | $0.0011 |
| Partial-hour allowance | One extra billed NAT hour and one extra load balancer hour | $0.0726 |
| **Modeled cost** | Baseline plus the allowances above | **$2.6224** |
| Extra contingency | Failed step or slower cleanup | $0.7500 |
| **Buffered model** | Rounded | **$3.37** |
| **Approved budget** | Credits only | **$4.00 before tax** |

The raw unit rates and source URLs are in [the price snapshot](evidence/aws-run-prices.json). The formulas and assumptions are in [the budget record](evidence/aws-run-budget.json). Monthly disk and storage rates use 720 hours for this short-run estimate. The worker disk type is not pinned by the source. gp2 is used as the higher of the checked gp2/gp3 rates. Capture the actual type before accepting the estimate.

NAT and Classic Load Balancer partial hours are billed as full hours. The model includes an extra hour for each to cover a billing boundary. Both traffic directions through NAT can add processing charges. Workers in other zones can also add regional transfer costs. The $0.50 transfer line is a reserve, not a measured amount. Stop new tests if observed traffic or public address count exceeds the assumptions. [NAT and IPv4 pricing](https://aws.amazon.com/vpc/pricing/), [load balancer pricing](https://aws.amazon.com/elasticloadbalancing/pricing/).

This estimate assumes two successful image builds, no node upgrades, no overlapping second cluster, no enhanced Inspector scanning, no paid add-on and no customer-managed KMS key. If actual settings add any of these, recalculate before continuing. ECR basic image scanning and enhanced Inspector scanning must not be treated as the same service.

The $4 is a spending target, not an automatic stop. AWS Budgets normally updates only up to three times daily, often 8-12 hours apart. It cannot protect a four-hour run on its own. Use elapsed time and resource inventory as the main controls. No Budget, SNS alert or automatic shutdown is created by this plan. [AWS Budgets update timing](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-managing-costs.html).

## Plan

### Aurika: approval and prerequisites before T0

- Agree the exact course account, `eu-north-1`, $4 before tax and the four-hour session. Approval must include cleanup of only this run's resources and disposable data. Previous homework budgets do not carry over.
- Select the separate public GitOps repository owned by `diagnosel`. Publication of the source branch and that repository needs separate GitHub authorization. Finish this before starting paid resources.
- Review the archived Kaniko image and decide whether it is acceptable for this disposable course run. No silent builder replacement or paid image subscription is included.
- Make the approved personal AWS session available. If it has expired, Aurika signs in. Do not change the account plan, upgrade to Paid, broaden access or grant new permissions without the relevant approval.

### Operator: read-only preflight after approval, before T0

- Confirm the AWS profile resolves to the approved account and role. Check the active account plan, credit expiry, available credits and access to EKS, ECR, EC2, NAT, EBS, S3 and DynamoDB. Do not count old credit values as current proof.
- Confirm at least four available Standard On-Demand vCPUs and room for two instances, one VPC, one NAT Gateway, one EIP, one load balancer and three EBS volumes. Account for existing usage. No quota-increase request is part of this plan.
- Confirm `c7i-flex.large` and the selected EKS x86 AMI are eligible for this account and offered in the planned zones. Public docs list the instance type as Free Tier eligible, but that does not prove this account can launch two nodes. [EC2 eligibility](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-free-tier-usage.html).
- Recheck EKS 1.37 standard support in Stockholm and available versions of EBS CSI, Pod Identity Agent and Metrics Server. Public EKS docs list 1.37 in standard support as of this plan. Verify account/region availability before apply. Do not switch to extended support. [EKS version lifecycle](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html).
- Check that the source, agent images and chart all use `amd64`. Recheck Kaniko and other agent manifests, Helm versions, plugin dependency advisories and registry scan configuration.
- Check for older `lesson-8-9` resources and private state. If anything already exists, stop and identify it. Do not adopt, import or delete it automatically. Use a fresh private run directory and a unique bucket owned only by this run.
- Confirm the required create and delete permissions, including `iam:PassRole`, EKS access, add-ons and Pod Identity. A failed node-group create can leave its Auto Scaling group launching billable instances. Do not leave it waiting indefinitely. [Managed node-group failure behavior](https://docs.aws.amazon.com/eks/latest/userguide/create-managed-node-group.html).
- Save an initial inventory and confirm access to both local and S3 state recovery. Fill `terraform.tfvars` and `backend.hcl` privately. The backend `allowed_account_ids` must match the approved account.

### Operator: deployment, proposed T0 to T+90 minutes

- Record the real T0, the T+3-hour cleanup start and T+4-hour completion target. Finish all non-cloud prerequisites first.
- Bootstrap only the six state-backend resources with local state, using the reviewed backend-only plan. Follow the commands in the [README](README.md#future-cloud-setup-only-after-separate-approval).
- Migrate the backend state to the new S3 bucket and verify the state addresses before applying the remaining infrastructure. Review the real plan: no destroy, replacement, import, unrelated account or old homework resource is acceptable.
- Create the infrastructure. Expect one EKS cluster, two Ready workers, three active add-ons and the planned IAM identities. If the control plane or nodes fail, keep the state and begin cleanup. Do not start a second attempt in parallel.
- Capture exact resource IDs in a private run manifest: VPC, cluster, node group, ASG, instances, root disks, NAT, EIP, security groups, ECR, bucket, table and IAM roles. Tags alone may not reach every service-created child.
- Create the dedicated kubeconfig. Confirm its account, cluster and context before each group of cluster writes. Keep the public API restricted to the approved `/32` address.
- Create the lab `django` namespace and its private application Secret. Set the same actual GitOps URL and ECR URL in platform Terraform. No secret goes into Git, a ConfigMap, a screenshot or the public evidence.
- Review and apply the platform plan only after EKS and EBS CSI work. Check the Jenkins PVC binds to an 8 GiB encrypted gp3 volume. Record its PV name and EBS volume ID immediately.
- Check available node memory and pod capacity before the build. If the planned two nodes cannot fit the lab, inspect requests and events. Do not add a node or use a larger type automatically.
- Configure only the temporary course Jenkins job and its scoped Git credential. Verify the Kubernetes cloud and `jenkins-agent` service account. Jenkins and Argo CD remain ClusterIP Services.

### QA: two deployments, proposed T+90 to T+150 minutes

- Run the first Jenkins job. Confirm its Kubernetes Agent, successful Kaniko build and ECR tag. Save the source commit, build number, tag and digest.
- Confirm Jenkins pushed only the GitOps chart image values to `main`. Save that Git commit and check the Application uses the same repository and `charts/django-app` path.
- Confirm Argo CD reaches `Synced` and `Healthy`. Record the migration hook result and verify the Deployment image matches the ECR tag. Verify Django HTTP and the database tests.
- Inspect the actual public load balancer type and address count. This budget models Classic Load Balancer across three zones. If AWS created another type or more addresses, stop new tests and recalculate.
- Make one small, separately approved source change. Let Jenkins SCM polling start the second build, without pressing Build Now. Confirm a new ECR tag, GitOps commit, migration hook and automatic Argo CD deployment. Save the linked results.
- Check the HPA has metrics and the two planned nodes remain the only workers. A separate load test is outside this short CI/CD run.

## Stop conditions and time controls

- No new deployment or full retry after T+2 hours 30 minutes. Use the remaining time for evidence and cleanup.
- Start cleanup no later than T+3 hours, even when a required check has not passed. An incomplete result is preferable to leaving paid resources running.
- Start cleanup earlier if estimated accrued spend reaches $3, traffic exceeds the allowance, an unexpected paid service appears, or the approved account/session changes. Estimate accrued spend from elapsed time, resources and traffic; do not wait for delayed billing data.
- If Jenkins, Argo CD or a migration remains stuck for 15 minutes, capture the exact failure and decide whether a small correction fits inside the existing time. Do not repeatedly restart a full failed stage.
- A second cluster, node-type change, extra worker, account upgrade, paid image or higher budget needs a revised plan and approval.
- T+4 hours is the intended completion target, not permission to abandon cleanup. If deletion is still pending, report the exact remaining resource IDs and continue only the approved cleanup. State any expected budget overrun immediately.

## Cleanup order

All steps below are future actions for the approved, disposable lab. Confirm the account, dedicated kubeconfig and private run manifest first. Never use account-wide delete commands or remove an unrelated namespace, volume, bucket, image or security group.

1. Save safe evidence while Jenkins and Argo CD are reachable. Back up any lab data Aurika chose to keep. The PostgreSQL pod uses temporary storage; its data is disposable under the future run approval.
2. Disable this lab's Jenkins job and polling. Wait for its active build to finish, or cancel only that lab build if the cleanup approval includes it. No image push may continue while ECR is being emptied.
3. Remove the `django` Argo CD Application before removing its resources. This Application has no deletion finalizer, so the workloads remain until explicitly removed. Confirm it cannot resync them.
4. Remove the `django` LoadBalancer Service and workloads through Kubernetes, then delete the dedicated `django` namespace. Keep EKS and its controllers running. Wait for the recorded load balancer, related ENIs and security groups to disappear. Do not force-remove finalizers to hide a pending cloud deletion. [EKS deletion order](https://docs.aws.amazon.com/eks/latest/userguide/delete-cluster.html).
5. Run and review a platform destroy plan while EKS is reachable. Remove the three Helm releases and the StorageClass. Then check both dedicated namespaces for leftover pods and PVCs. Helm-created namespaces or kept Argo CD CRDs can remain until the cluster is deleted; they do not justify preserving billable children.
6. Confirm the Jenkins PVC and PV are gone and the exact EBS volume is deleted. Keep EBS CSI and its IAM role until this check passes. A successful Helm/Terraform return alone does not prove the disk is gone.
7. List all images in `lesson-8-9-django`. Review the run-owned digests, including any images from failed build attempts. Delete only those digests, inspect the API `failures` result and confirm the repository is empty. The source does not enable forced ECR deletion. [ECR digest deletion](https://docs.aws.amazon.com/cli/latest/reference/ecr/batch-delete-image.html).
8. Make a private infrastructure state backup. Disable the S3 backend block and run `terraform init -migrate-state` to copy state back to local. Confirm all expected managed addresses are still present. Do not use `-reconfigure` as a substitute; it skips migration. [Terraform state migration](https://developer.hashicorp.com/terraform/cli/commands/init).
9. Review a real infrastructure destroy plan from the private run directory. It must target only this run. Apply it to remove the node group, EKS, add-ons, IAM, ECR, NAT, EIP, network and backend. The S3 module has `force_destroy = true`: it must be the new run-only bucket, with no unrelated objects or state.
10. Wait for the recorded nodes and ASG children to stop, the root disks to disappear, NAT to reach `deleted` and the EIP to be released. Inspect deletion errors instead of immediately repeating the whole destroy. Use only IDs from the manifest and documented ownership links.
11. Perform the independent absence checks below. Compare the final inventory with both the manifest and Terraform state. Save the UTC completion time and restore the source backend file name in the private run directory.

GitHub repositories and portfolio source remain. They are not part of AWS cleanup. Any private state, credentials or recovery backup stays outside Git and the submission ZIP. Revoke the temporary Git token when it is no longer needed, through its owner.

### Independent cleanup evidence

| Check | Required final proof |
| --- | --- |
| Infrastructure and platform state | No managed resources remain in either state. Data-source entries alone are not running resources. |
| EKS | Cluster and managed node group not found in the approved account/region. |
| Compute | All recorded worker instances terminated; no live ASG or launch-template child remains for this run. |
| Storage | Jenkins EBS volume and both root volumes deleted; no run-owned snapshots were created or left behind. |
| Public endpoint | Recorded Classic Load Balancer absent. Check ELBv2 too if the actual type differed. |
| Network | NAT deleted, EIP allocation absent, VPC and all owned ENIs/security groups removed. |
| Registry | ECR repository absent, after successful image cleanup. |
| Backend | Unique S3 bucket and lock table absent, after state migration and destruction. |
| IAM | Four lab roles, policies/attachments, cluster access and Pod Identity associations removed. |
| Credentials | No public artifact contains the token, passwords, real state or kubeconfig. |

A specific `NotFound` response is absence proof. `AccessDenied`, expired credentials, a timeout or an empty response from the wrong region is not. Do not call cleanup complete until every recorded billable resource is accounted for. Deleted NAT entries may remain visible with state `deleted`; that differs from a live gateway.

### Partial-run recovery

- Backend-only failure: use its local state and remove only the created backend resources. No cluster connection is required.
- Infrastructure failure: preserve the partially written state. Check failed node groups and their ASG/EC2 children before destruction. Do not assume a failed apply created nothing.
- Platform failure: inspect any PVC, PV, EBS volume and load balancer left by a failed or rolled-back Helm release before deleting EKS.
- Pipeline or application failure: save the failure, stop this lab's writers and use the same cleanup order. Remove any pushed images even when the application never became Healthy.
- Expired session: Aurika restores access. Preserve the run manifest and both states. Resume cleanup of the same resources after verifying identity; do not rebuild the lab to regain access.
- Stuck deletion: keep the exact error and resource ID, inspect its dependencies and request approval only if recovery would touch something outside this run. Never remove state entries to make a destroy look complete.

## Sources and planning evidence

- [EKS standard and extended support prices](https://aws.amazon.com/eks/pricing/)
- [EKS managed-node cost model](https://docs.aws.amazon.com/eks/latest/userguide/managed-node-groups.html)
- [NAT and IPv4 pricing](https://aws.amazon.com/vpc/pricing/)
- [Classic Load Balancer pricing](https://aws.amazon.com/elasticloadbalancing/pricing/)
- [EBS pricing and time units](https://aws.amazon.com/ebs/pricing/)
- [ECR pricing](https://aws.amazon.com/ecr/pricing/)
- [Account service availability](https://docs.aws.amazon.com/accounts/latest/reference/supported-services-sign-up-new.html)
- [Public regional unit-rate evidence](evidence/aws-run-prices.json)
- [Budget formulas](evidence/aws-run-budget.json)
- [Mocked infrastructure inventory](evidence/offline-resource-inventory.json)

This planning evidence does not prove quotas, IAM permissions, an actual cloud plan, resource creation or final cleanup. The approved run must complete the preflight checks above before T0. Account-plan and credit observations are kept in the private course note.
