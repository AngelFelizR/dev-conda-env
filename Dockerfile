# =============================================================================
#  Nothing project-specific here — the environment comes from envs/*.yml.
# =============================================================================
# dev-conda-env — private dev container (SSH + one conda environment).
# Runtime image: miniforge3 base + a single environment created from a conda
# yml (envs/<env>.yml). The same env can carry Python, R and Quarto — add the
# packages to the yml and rebuild. sshd runs as root; SSH sessions log in as
# `dev` (uid 1000 = your `id -u`), so files written in the mounted repo keep
# the host's owner.
#
#   ./build.sh envs/<env>.yml          # build the image
#   ./setup.sh envs/<env>.yml          # start + install your SSH key
#   ssh <Host>                         # repo mounted at /home/dev/project
#
# build.sh/setup.sh stage the spec into .envspec/; this Dockerfile COPYs it and
# creates the environment from it.
# =============================================================================

ARG MINIFORGE_IMAGE=condaforge/miniforge3:24.11.3-0

FROM ${MINIFORGE_IMAGE}

USER root

# sshd + the few system tools the container needs. ca-certificates for git
# over https; procps for `ps` (editors/servers use it); curl/unzip/tar for
# the Positron Remote SSH server bootstrap.
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        openssh-server \
        procps \
        git \
        ca-certificates \
        curl \
        unzip \
        tar \
    && rm -rf /var/lib/apt/lists/*

# conda-lock, for installing frozen environments from a committed lockfile.
# Pinned to match lock.sh (they must agree on the lock format).
ARG CONDA_LOCK_VERSION=4.1.0
RUN pip install --no-cache-dir "conda-lock==${CONDA_LOCK_VERSION}"

# The environment spec staged by build.sh/setup.sh (conda yml + optional lock).
# If env.lock.yml is present, install frozen from it (solveless); otherwise
# create from the yml directly ("free" mode). A stable
# `/opt/conda/envs/current` symlink makes the rest of the image (PATH, the ssh
# environment, etc.) independent of the environment's name.
COPY .envspec/ /tmp/envspec/
RUN name="$(grep -E '^name:' /tmp/envspec/env.yml | awk '{print $2}')" && \
    if [ -f /tmp/envspec/env.lock.yml ]; then \
        conda-lock install --copy --prefix "/opt/conda/envs/${name}" /tmp/envspec/env.lock.yml; \
    else \
        conda env create -f /tmp/envspec/env.yml; \
    fi && \
    ln -sfn "/opt/conda/envs/${name}" /opt/conda/envs/current && \
    rm -rf /tmp/envspec && \
    conda clean -afy

# Image-level env so `docker compose exec dev <cmd>` also sees the env.
#
# The QUARTO_* vars are normally wired by `conda activate` (quarto's activate.d
# script): the conda-forge `quarto` package is split into separate `deno`,
# `pandoc`, `esbuild`, `typst` and `dart-sass` packages, and its launcher
# locates them via these vars. Because this image uses a `current` symlink
# instead of activation, they are set here explicitly. They are inert if
# `quarto` is not in the environment.
ENV PATH="/opt/conda/envs/current/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    CONDA_DEFAULT_ENV="current" \
    QUARTO_DENO="/opt/conda/envs/current/bin/deno" \
    QUARTO_DENO_DOM="/opt/conda/envs/current/lib/deno_dom.so" \
    QUARTO_PANDOC="/opt/conda/envs/current/bin/pandoc" \
    QUARTO_ESBUILD="/opt/conda/envs/current/bin/esbuild" \
    QUARTO_TYPST="/opt/conda/envs/current/bin/typst" \
    QUARTO_TYPST_GATHER="/opt/conda/envs/current/bin/typst-gather" \
    QUARTO_DART_SASS="/opt/conda/envs/current/bin/sass" \
    QUARTO_SHARE_PATH="/opt/conda/envs/current/share/quarto" \
    QUARTO_CONDA_PREFIX="/opt/conda/envs/current"

# The `dev` login user (uid 1000 = host user). Host keys are already generated
# by the openssh-server post-install script (baked into the image), so
# restarting the container does not churn the host's known_hosts.
# `-p '*'` sets the shadow field to '*' (vs useradd's default '!'): sshd treats
# '!' as a locked account and refuses even pubkey logins, while '*' disables
# password login but allows the key.
RUN useradd -u 1000 -m -s /bin/bash -p '*' dev && \
    mkdir -p /home/dev/.ssh /run/sshd && \
    chown -R 1000:1000 /home/dev && \
    chmod 700 /home/dev/.ssh && \
    sed -i 's|conda activate base|export PATH="/opt/conda/envs/current/bin:/opt/conda/bin:$PATH"|' /home/dev/.bashrc && \
    printf '%s\n' \
        'export QUARTO_DENO=/opt/conda/envs/current/bin/deno' \
        'export QUARTO_DENO_DOM=/opt/conda/envs/current/lib/deno_dom.so' \
        'export QUARTO_PANDOC=/opt/conda/envs/current/bin/pandoc' \
        'export QUARTO_ESBUILD=/opt/conda/envs/current/bin/esbuild' \
        'export QUARTO_TYPST=/opt/conda/envs/current/bin/typst' \
        'export QUARTO_TYPST_GATHER=/opt/conda/envs/current/bin/typst-gather' \
        'export QUARTO_DART_SASS=/opt/conda/envs/current/bin/sass' \
        'export QUARTO_SHARE_PATH=/opt/conda/envs/current/share/quarto' \
        'export QUARTO_CONDA_PREFIX=/opt/conda/envs/current' \
        >> /home/dev/.bashrc

# sshd gives sessions its own PATH, not the image ENV, so the env vars that
# matter are injected via ~/.ssh/environment (PermitUserEnvironment yes).
RUN printf '%s\n' \
    'PATH=/opt/conda/envs/current/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' \
    'CONDA_DEFAULT_ENV=current' \
    'QUARTO_DENO=/opt/conda/envs/current/bin/deno' \
    'QUARTO_DENO_DOM=/opt/conda/envs/current/lib/deno_dom.so' \
    'QUARTO_PANDOC=/opt/conda/envs/current/bin/pandoc' \
    'QUARTO_ESBUILD=/opt/conda/envs/current/bin/esbuild' \
    'QUARTO_TYPST=/opt/conda/envs/current/bin/typst' \
    'QUARTO_TYPST_GATHER=/opt/conda/envs/current/bin/typst-gather' \
    'QUARTO_DART_SASS=/opt/conda/envs/current/bin/sass' \
    'QUARTO_SHARE_PATH=/opt/conda/envs/current/share/quarto' \
    'QUARTO_CONDA_PREFIX=/opt/conda/envs/current' \
    > /home/dev/.ssh/environment && \
    chown 1000:1000 /home/dev/.ssh/environment && \
    chmod 600 /home/dev/.ssh/environment

RUN printf '%s\n' \
    'Port 22' \
    'PermitRootLogin no' \
    'PubkeyAuthentication yes' \
    'PasswordAuthentication no' \
    'KbdInteractiveAuthentication no' \
    'ChallengeResponseAuthentication no' \
    'AuthorizedKeysFile .ssh/authorized_keys' \
    'PermitUserEnvironment yes' \
    'UsePAM no' \
    'PrintMotd no' \
    'PidFile /run/sshd.pid' \
    > /etc/ssh/sshd_config

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 22
WORKDIR /home/dev/project
CMD ["/entrypoint.sh"]
