# Django GitOps chart

This directory is the content for a separate public Git repository owned by `diagnosel`. Its remote has not been selected or created. Use branch `main` and keep the chart at `charts/django-app`.

Jenkins changes `image.repository` and `image.tag` in `charts/django-app/values.yaml`. Argo CD watches that commit and deploys the chart. Use the same repository URL in the platform Terraform settings.

The initial image is an example and cannot deploy. The first successful Jenkins build replaces it with the real ECR repository and tag.

Create `django-app-secrets` in the dedicated `django` namespace before deployment. It must contain `DJANGO_SECRET_KEY` and `POSTGRES_PASSWORD`. Never commit these values.

PostgreSQL uses temporary pod storage. This chart is a disposable course lab, not a production database setup.

ConfigMap and database resources use wave `-2`. Migrations run as an Argo CD `Sync` hook in wave `-1`. The web Deployment follows in wave `0`.
