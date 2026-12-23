#!/bin/sh
set -eu
set +x

cd "$WORKSPACE/gitops"
git add -- charts/django-app/values.yaml
if git diff --cached --quiet; then
    exit 0
fi
git -c user.name=diagnosel -c user.email=diagnosel@users.noreply.github.com \
    commit -m "Update Django image to $IMAGE_TAG"

# Git calls this helper only when it needs the HTTPS username or password.
export GIT_ASKPASS="$WORKSPACE/final-project/ci/git_askpass.sh"
export GIT_TERMINAL_PROMPT=0
git push origin HEAD:main
