# Django GitOps chart

This chart is published in [diagnosel/goit-devops-gitops](https://github.com/diagnosel/goit-devops-gitops). It uses branch `main` and chart path `charts/django-app`.

Two automatic deployments passed on 13 December 2026. All AWS lab resources and images were then deleted. The separate repository keeps the tested values as evidence. A new run must create new infrastructure and build new images. See the [runtime record](https://github.com/diagnosel/goit-devops/blob/lesson-8-9/lesson-8-9/evidence/aws-verification.md).

Jenkins changes `image.repository` and `image.tag` in `charts/django-app/values.yaml`. Argo CD watches that commit and deploys the chart. Use the same repository URL in the platform Terraform settings.

The initial image is an example and cannot deploy. The first successful Jenkins build replaces it with the real ECR repository and tag.

Create `django-app-secrets` in the dedicated `django` namespace before deployment. It must contain `DJANGO_SECRET_KEY` and `POSTGRES_PASSWORD`. Never commit these values.

PostgreSQL uses temporary pod storage. This chart is a disposable course lab, not a production database setup.

ConfigMap and database resources use wave `-2`. Migrations run as an Argo CD `Sync` hook in wave `-1`. The web Deployment follows in wave `0`.
