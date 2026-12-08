#!/bin/bash
# =============================================================================
#  TO EDIT — rename to setup.sh after personalizing.
#  ---------------------------------------------------------------------------
#  WHAT TO CHANGE:
#    1. PROJECT_NAME default (`myproject` -> yours).
#    2. The ~/.ssh/config block in the comment below (Host/HostName).
# =============================================================================
# dev-conda-env — start the dev container for a given environment spec and
# install your SSH public key.
#
#   ./setup.sh envs/<env>.yml
#
# Add once to ~/.ssh/config (same Host for every environment — only one runs
# at a time, all on port 2222):
#
#   Host myproject
#       HostName 127.0.0.1
#       User dev
#       Port 2222
#       IdentityFile ~/.ssh/id_ed25519
# =============================================================================
set -euo pipefail

ENV_SPEC="${1:?usage: ./setup.sh envs/<env>.yml}"
[ -f "$ENV_SPEC" ] || { echo "no such spec file: $ENV_SPEC"; exit 1; }

case "$ENV_SPEC" in
    *.yml|*.yaml) ;;
    *) echo "unsupported spec '$ENV_SPEC' (expected a conda env yml)"; exit 1 ;;
esac

PROJECT_NAME="${PROJECT_NAME:-myproject}"
PORT="${PORT:-2222}"
SSH_PUBKEY="${SSH_PUBKEY:-$HOME/.ssh/id_ed25519.pub}"

rm -rf .envspec && mkdir -p .envspec
cp "$ENV_SPEC" .envspec/env.yml
base="$(basename "$ENV_SPEC" .yml)"
base="${base%.yaml}"

NAME="${PROJECT_NAME}-${base}"
IMAGE="${NAME}:latest"
CONTAINER="${NAME}"

export ENV_SPEC IMAGE CONTAINER PORT PROJECT_NAME

cat > .env <<EOF
PROJECT_NAME=${PROJECT_NAME}
PORT=${PORT}
ENV_SPEC=${ENV_SPEC}
IMAGE=${IMAGE}
CONTAINER=${CONTAINER}
EOF

# The Positron REH volume is external (seeded by hand once); create the empty
# one if it is not there yet -- the client downloads into it.
docker volume create positron-server >/dev/null

# Build if the image is not there yet (first run), then start.
if [ "$(docker images -q "$IMAGE" 2>/dev/null)" = "" ]; then
    echo "building ${IMAGE} (first run)..."
    ./build.sh "$ENV_SPEC"
fi

docker compose up -d

echo "Waiting for SSH service to be ready..."
sleep 3

if [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null)" = "true" ]; then
    docker cp "$SSH_PUBKEY" "$CONTAINER:/home/dev/.ssh/authorized_keys"
    docker exec -u 0 "$CONTAINER" chown 1000:1000 /home/dev/.ssh/authorized_keys
    docker exec -u 0 "$CONTAINER" chmod 600 /home/dev/.ssh/authorized_keys
    echo "Ready! Connect with: ssh myproject"
else
    echo "ERROR: The container $CONTAINER stopped unexpectedly."
    echo "Check the reasons by running: docker logs $CONTAINER"
    exit 1
fi
