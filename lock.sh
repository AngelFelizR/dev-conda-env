#!/bin/bash
# =============================================================================
#  WHAT TO CHANGE: nothing normally. The CONDA_LOCK_VERSION below must match
#  the one pinned in the Dockerfile (they have to agree on the lock format).
# =============================================================================
# dev-conda-env — (re)generate a reproducible lockfile for every envs/*.yml.
#
#   ./lock.sh
#
# Runs conda-lock inside a throwaway miniforge container (nothing is installed
# on the host) and writes envs/<name>.conda-lock.yml next to each spec, pinned
# to linux-64 and linux-aarch64. Commit the lock; build.sh then installs from
# it frozen (no solver). Without a lock, build.sh falls back to solving the yml
# directly ("free" mode).
# =============================================================================
set -euo pipefail

case "$(uname -s 2>/dev/null)" in
    MINGW*|MSYS*|CYGWIN*) OS=windows ;;
    *)                    OS=unix ;;
esac

CONDA_LOCK_VERSION="4.1.0"
IMAGE="condaforge/miniforge3:24.11.3-0"

for spec in envs/*.yml envs/*.yaml; do
    [ -f "$spec" ] || continue
    # Skip previously generated lockfiles: `envs/*.yml` also matches
    # `envs/<name>.conda-lock.yml`, which is not an environment spec.
    case "$spec" in
        *.conda-lock.yml) continue ;;
    esac
    base="$(basename "$spec" .yml)"
    base="${base%.yaml}"
    lock="envs/${base}.conda-lock.yml"
    echo "locking $spec -> $lock"
    docker run --rm -v "$PWD:/work" -w /work "$IMAGE" sh -c \
        "pip install -q \"conda-lock==${CONDA_LOCK_VERSION}\" && \
         conda-lock lock -f \"$spec\" -p linux-64 -p linux-aarch64 --lockfile \"$lock\""
done

# The container writes the locks as root; hand them back to the invoking user.
# (Only meaningful on Linux/macOS hosts; on Windows Docker Desktop manages the
# ownership, and `id -u`/`id -g` are not available there.)
if [ "$OS" != windows ]; then
    docker run --rm -v "$PWD/envs:/e" "$IMAGE" chown -R "$(id -u):$(id -g)" /e
fi

echo "done. Commit envs/*.conda-lock.yml and rebuild with ./build.sh <spec>."
