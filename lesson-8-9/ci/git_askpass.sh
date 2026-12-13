#!/bin/sh
set -eu
case "$1" in
    *Username*) printf '%s\n' "$GITOPS_USER" ;;
    *Password*) printf '%s\n' "$GITOPS_TOKEN" ;;
    *) exit 1 ;;
esac
