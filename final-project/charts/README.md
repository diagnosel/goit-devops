# Final project GitOps chart

Copy `charts/django-app` to the separate GitOps repository selected for the final project. The Argo CD Application watches this chart on the GitOps repository's `main` branch.

The chart starts with an example ECR URL and image tag. Jenkins replaces both values after pushing the first image to `final-project-django`. Platform Terraform passes the RDS settings to Argo CD. Create the referenced Django Kubernetes Secret before the first sync.
