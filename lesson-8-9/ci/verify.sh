#!/bin/sh
# Run from lesson-8-9 in an isolated Linux lab. These checks do not use AWS.
set -eu

terraform fmt -check -recursive
terraform init -backend=false -input=false
terraform validate
terraform test -no-color
terraform -chdir=platform init -backend=false -input=false
terraform -chdir=platform validate
terraform -chdir=platform test -no-color
python3 -m unittest discover -s tests -p 'test_*.py' -v
helm lint --strict gitops-repo/charts/django-app
helm lint --strict modules/argo_cd/charts \
    --set-string repository.url=https://github.com/diagnosel/example-course-gitops.git
for script in ci/push_values.sh ci/git_askpass.sh ci/verify.sh; do
    sh -n "$script"
done
