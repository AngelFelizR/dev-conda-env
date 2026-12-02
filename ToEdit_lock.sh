#!/bin/bash
# =============================================================================
#  TO EDIT — rename to lock.sh after personalizing.
#  ---------------------------------------------------------------------------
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

CONDA_LOCK_VERSION="4.1.0"
IMAGE="condaforge/miniforge3:24.11.3-0"

for spec in envs/*.yml envs/*.yaml; do
    [ -f "$spec" ] || continue
    base="$(basename "$spec" .yml)"
    base="${base%.yaml}"
    lock="envs/${base}.conda-lock.yml"
    echo "locking $spec -> $lock"
    docker run --rm -v "$PWD:/work" -w /work "$IMAGE" sh -c \
        "pip install -q \"conda-lock==${CONDA_LOCK_VERSION}\" && \
         conda-lock lock -f \"$spec\" -p linux-64 -p linux-aarch64 --lockfile \"$lock\""
done

# The container writes the locks as root; hand them back to the invoking user.
docker run --rm -v "$PWD/envs:/e" "$IMAGE" chown -R "$(id -u):$(id -g)" /e

echo "done. Commit envs/*.conda-lock.yml and rebuild with ./build.sh <spec>."
