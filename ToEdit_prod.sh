#!/bin/bash
# =============================================================================
#  TO EDIT — customize for each project. When done, rename:
#           ToEdit_prod.sh -> prod.sh
#  ---------------------------------------------------------------------------
#  WHAT TO CHANGE: nothing normally. The dev image tag is read from .env
#  (written by ./build.sh / ./setup.sh); the prod image tag defaults to
#  <PROJECT_NAME>:prod. Override either at call time: DEV_IMAGE=... ./prod.sh
# =============================================================================
# Builds the production image (static site) from the dev image + the repo.
#
#   ./prod.sh                                  # builds <project>:prod
#   docker run --rm -p 8080:80 <project>:prod  # serve it
#
# The render stage bases on the dev image (it already carries the conda env:
# R, Python, Quarto, pandoc and every package, plus the QUARTO_* / PATH env).
# The prod image itself is tiny — only nginx + the rendered _site/.
set -euo pipefail

# Resolve defaults from .env (written by build.sh/setup.sh) if present.
if [ -f .env ]; then
    set -a; . ./.env; set +a
fi

DEV_IMAGE="${DEV_IMAGE:-${IMAGE:-myproject-dev:latest}}"
PROD_IMAGE="${PROD_IMAGE:-${PROJECT_NAME:-myproject}:prod}"

if [ -z "$(docker images -q "$DEV_IMAGE" 2>/dev/null)" ]; then
    echo "dev image $DEV_IMAGE not found — build it first with ./build.sh <spec>"
    exit 1
fi

# The prod context is the repo SOURCE (not just .envspec/ as in the dev build),
# so it needs a different .dockerignore. Swap it in for the duration, then
# restore.
if [ -f .dockerignore.prod ]; then
    if [ -f .dockerignore ]; then mv .dockerignore .dockerignore.dev; fi
    cp .dockerignore.prod .dockerignore
    trap 'rm -f .dockerignore; [ -f .dockerignore.dev ] && mv .dockerignore.dev .dockerignore' EXIT
fi

docker build -f prod.Dockerfile -t "$PROD_IMAGE" --build-arg DEV_IMAGE="$DEV_IMAGE" .
echo "done: $PROD_IMAGE"
echo "serve it with: docker run --rm -p 8080:80 $PROD_IMAGE"
