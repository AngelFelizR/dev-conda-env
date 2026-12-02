#!/bin/bash
# =============================================================================
#  TO EDIT — rename to build.sh after personalizing.
#  ---------------------------------------------------------------------------
#  WHAT TO CHANGE: the PROJECT_NAME default below (`myproject` -> yours). You
#  can also pass it at call time: PROJECT_NAME=foo ./build.sh envs/foo.yml
# =============================================================================
# dev-conda-env — build the dev image for a given conda environment spec.
#
#   ./build.sh envs/<env>.yml
#
# The image/container names and the port are derived from the spec and the
# project name:
#   envs/chapter06.yml -> image myproject-chapter06:latest
#
# The spec is staged into .envspec/ (gitignored) and the resolved variables are
# written to .env, so bare `docker compose` commands (exec/down/logs) afterwards
# target the same environment.
# =============================================================================
set -euo pipefail

ENV_SPEC="${1:?usage: ./build.sh envs/<env>.yml}"
[ -f "$ENV_SPEC" ] || { echo "no such spec file: $ENV_SPEC"; exit 1; }

case "$ENV_SPEC" in
    *.yml|*.yaml) ;;
    *) echo "unsupported spec '$ENV_SPEC' (expected a conda env yml)"; exit 1 ;;
esac

PROJECT_NAME="${PROJECT_NAME:-myproject}"
PORT="${PORT:-2222}"

# --- stage the spec + derive the name ---
rm -rf .envspec && mkdir -p .envspec
cp "$ENV_SPEC" .envspec/env.yml
base="$(basename "$ENV_SPEC" .yml)"
base="${base%.yaml}"

# Stage the lockfile if one is committed next to the spec; the Dockerfile then
# installs frozen from it instead of solving the yml.
spec_dir="$(dirname "$ENV_SPEC")"
[ -f "${spec_dir}/${base}.conda-lock.yml" ] && \
    cp "${spec_dir}/${base}.conda-lock.yml" .envspec/env.lock.yml

NAME="${PROJECT_NAME}-${base}"
IMAGE="${NAME}:latest"
CONTAINER="${NAME}"

export ENV_SPEC IMAGE CONTAINER PORT PROJECT_NAME

# Persist the resolved state so later bare `docker compose ...` resolves the
# same environment (compose reads .env when no shell var is set).
cat > .env <<EOF
PROJECT_NAME=${PROJECT_NAME}
PORT=${PORT}
ENV_SPEC=${ENV_SPEC}
IMAGE=${IMAGE}
CONTAINER=${CONTAINER}
EOF

docker compose build
echo "done: ${IMAGE}"
