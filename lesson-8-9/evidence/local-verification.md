# HW8-9: local verification

Result: PASS for the local checks on 13 December 2026. This is not a live CI/CD result.

## What happened

Checked: both Terraform roots, rendered Helm resources, image updates, local Git writes and Jenkinsfile syntax.

Found: all final local checks passed. Review fixes cover the backend account setting, ECR cleanup order, mixed-case source repository URLs and shell syntax checks for every helper.

Next step: review the source and select the separate GitOps repository. A later cloud run needs its own approval, resource plan, cost limit and cleanup plan.

## Results

| Case | Type | Result | Short note |
| --- | --- | --- | --- |
| Terraform formatting and validation | AUTO | PASS | Infrastructure and platform roots passed. |
| Infrastructure contracts | AUTO | PASS | 8 test runs with a mocked AWS provider. |
| Platform contracts | AUTO | PASS | 6 test runs with mocked Helm and Kubernetes providers. |
| Chart and helper tests | AUTO | PASS | 24 Python tests, with no skipped tests. |
| Helm lint | AUTO | PASS | Django and Application charts passed strict lint. Only optional icon notes remain. |
| Upstream chart values | AUTO | PASS | Jenkins 5.15.9 and Argo CD 10.20.9 rendered with the supplied settings. Included in the 24 Python tests. |
| Jenkinsfile syntax | AUTO | PASS | Real Jenkins Declarative linter returned `Jenkinsfile successfully validated.` |
| Agent image availability | AUTO | PASS | All four specified image manifests were found in public registries. This is not a security scan. |
| Source preservation | AUTO | PASS | `lesson-7` has no diff. The copied Django app matches HW7 byte for byte. |

The local Git test used disposable bare repositories. It verified the `main` update, a second no-change run and a rejected push after another writer advanced `main`. It did not contact GitHub.

## Problems

No unresolved local check failure remains. The selected Kaniko image comes from the archived upstream project. Review or replace that course dependency before approving a real cloud run.

## Pending work

No real Jenkins build, SCM polling, ECR upload, GitHub write or Argo CD sync was executed. These checks need the approved course cluster, the actual separate GitOps repository and a scoped Jenkins credential. During a later approved run, record the job result, matching image tag, Git commit, Application revision and a second automatic deployment. The owner for that run is the person who approves and operates the course lab.

## Evidence

The full local command log is in the course note directory as `local-verification.log`. This submission-safe summary contains no state, kubeconfig, admin password or rendered Secret.

The mixed-case guard test was observed failing against the old code, then passed after the fix. Terraform reported `Missing expected failure` before the fix. The image update test first failed because its script did not exist. A chart test also caught the missing database Service wave before it was added.

## Technical details

- Host: isolated local Lima VM, Ubuntu 24.04.4 LTS ARM64.
- Tools: Terraform 1.17.2, Helm 4.3.2, Python 3.12.3, Git 2.43.0 and PyYAML 6.0.1.
- Minimum Terraform 1.7 is declared because tests use provider mocking. The minimum version was not separately tested.
- Terraform providers: AWS 6.74.0, Helm 3.3.0 and Kubernetes 2.38.0. Provider locks are included.
- Jenkins lint: official `jenkins/jenkins:2.580.3-jdk25` with the four pinned plugins and current dependency versions. The container ran with `--network none`, published no port and executed only the linter. It exited and was removed automatically.
- A first plugin build with minimum dependencies reported security advisories. The final settings use current compatible dependencies, as the upstream chart does by default. The final plugin-manager build reported no security-warning lines. This is not a full vulnerability scan.
- Registry manifests checked: `alpine/git:2.49.1`, `python:3.12-alpine`, `public.ecr.aws/aws-cli/aws-cli:2.27.49` and `gcr.io/kaniko-project/executor:v1.23.2-debug`.
- No AWS account API call, resource deployment, remote Git write, commit, push or LMS submission was made.

Commands run from `lesson-8-9`:

```bash
terraform fmt -recursive
COURSE_CHART_CACHE=/home/aurikasarieva.guest/hw89-tools sh ci/verify.sh
```

`ci/verify.sh` lists the complete formatting, initialization, validation, mocked test, Python, Helm and shell syntax commands. Registry downloads and local container builds use network access. They do not create cloud resources.
