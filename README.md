# dev-conda-env

Template for a **private, isolated** per-environment development container
based on **Docker + Conda (miniforge3)**. Copy it into a project, personalize
the files marked `ToEdit_`, and you get an SSH-able container with a **conda
environment** of your choice — Python, R, Quarto, or all three — without
touching your machine.

> This repo is the template. When you copy it *into* a project, gitignore the
> private files there (see "When copying into a project").

## The mental model

- One **Dockerfile** (`Dockerfile`) is generic: it creates a conda
  environment from the spec you pass (`envs/*.yml`), adds `sshd` + a `dev`
  user, and starts the SSH daemon.
- `./build.sh <spec>` builds an image; `./setup.sh <spec>` starts the container
  and installs your SSH key.
- Each environment is a separate image, so chapters/projects with conflicting
  dependencies never collide. Only **one** container runs at a time (single
  port, single shared Positron volume).

## Why this works

1. **Isolation.** Python, R and every tool live in the container; your system's
   Python/R are never touched.
2. **One conda environment per spec.** The spec is a full conda yml. The image
   derives its `current` symlink from the environment's `name:`, so the
   container stays generic.
3. **Python *and* R *and* Quarto.** They are all just conda-forge packages
   (`python`, `r-base`, `r-*`, `quarto`, `jupyter`). Adding R to a Python
   environment is editing one list.
4. **SSH + non-root `dev` user.** Files you write in the mounted repo keep the
   host's owner (UID 1000).

## Files and what to edit

Files with the `ToEdit_` prefix are the ones you personalize; the rest are
generic.

| File | What it is | Edit |
|---|---|---|
| `Dockerfile` | Runtime image (conda env + sshd + dev) | no |
| `docker-compose.yml` | Compose (service + volumes) | no |
| `ToEdit_build.sh` | Builds the image | `PROJECT_NAME` default |
| `ToEdit_setup.sh` | Starts + installs SSH key | `PROJECT_NAME` default |
| `lock.sh` | Regenerates the conda lockfiles | nothing normally |
| `prod.Dockerfile` | Production image (render + nginx) | `DEV_IMAGE` tag |
| `prod.sh` | Builds the production image | nothing normally |
| `ToEdit_prod-compose.yml` | Production compose | image/ports |
| `entrypoint.sh` | sshd bootstrap | no |
| `.env.example` | Defaults (`PROJECT_NAME`, `PORT`) | copy to `.env` |
| `.dockerignore` | Dev build context | no |
| `.dockerignore.prod` | Prod build context | no |
| `envs/example.yml` | Example conda environment | replace with yours |

### Step 0 — rename + personalize

After personalizing, drop the `ToEdit_` prefix from the three remaining files:

```
ToEdit_build.sh         -> build.sh
ToEdit_setup.sh         -> setup.sh
ToEdit_prod-compose.yml -> prod-compose.yml
```

Set your project name (used for image/container names) in
`ToEdit_build.sh`/`ToEdit_setup.sh` (default `myproject`), or pass it at call
time: `PROJECT_NAME=foo ./build.sh envs/foo.yml`.

## Start a project

1. Copy this folder into your project.
2. Drop the `ToEdit_` prefix (table above) and set `PROJECT_NAME`.
3. Put your spec(s) in `envs/*.yml`.
4. `./build.sh <spec>`
5. `./setup.sh <spec>`
6. `ssh <Host>`

Add once to `~/.ssh/config` (same Host for every environment — only one runs
at a time):

```
Host myproject
    HostName 127.0.0.1
    User dev
    Port 2222
    IdentityFile ~/.ssh/id_ed25519
```

The repo is mounted at `/home/dev/project`.

## Workflow

```sh
./build.sh envs/chapter06.yml      # image <project>-chapter06
./setup.sh envs/chapter06.yml      # start + install SSH key

ssh myproject                      # repo at /home/dev/project, env active

docker compose exec dev python ...  # run a command directly (uses .env state)
docker compose exec dev Rscript ... # run R
docker compose down                 # stop + remove (uses .env state)
```

`build.sh`/`setup.sh` stage the spec into `.envspec/` (gitignored) and write the
resolved variables to `.env`, so bare `docker compose` commands
(exec/down/logs) afterwards target the same environment.

### Naming

Image/container `<PROJECT_NAME>-<spec basename>` (e.g. `mlewp-chapter06`).
The `name:` in the yml is the *conda* environment name (used for the `current`
symlink); keep it matching the filename for clarity.

## Adding / changing packages

- Edit `envs/<env>.yml` and re-run `./build.sh envs/<env>.yml`. Prefer conda
  (conda-forge) for native/binary packages (`numpy`, `pandas`, `scikit-learn`,
  `prophet`, `pyspark`, `torch`, `tensorflow`, `ray`, `xgboost`, `mlflow`,
  `kaggle`); put pure-python packages under `pip:`.
- **R**: add `r-base` and the packages as `r-*` (`r-dplyr`, `r-ggplot2`,
  `r-knitr`, `r-rmarkdown`, ...). conda-forge carries almost all of CRAN.
- **R from GitHub/CRAN** (when a package is not on conda-forge): `r-pak` is
  available in the environment, so inside the container run
  `Rscript -e 'pak::pak("user/repo")'`. This is *not* captured in the yml (same
  as a manual `pip install`) — for reproducibility prefer conda-forge and note
  any `pak` installs.

## Reproducibility (conda-lock)

Pinning top-level versions in `environment.yml` is not enough for bit-exact
builds: conda re-solves *transitive* dependencies each run. `conda-lock`
freezes the whole resolved graph (versions + hashes) into a lockfile, and
installing from it skips the solver.

```sh
./lock.sh                                  # regenerate envs/*.conda-lock.yml
git commit envs/example.yml envs/example.conda-lock.yml
./build.sh envs/example.yml                # installs frozen from the lock
```

- `./lock.sh` runs `conda-lock` in a throwaway miniforge container (nothing is
  installed on the host) and writes `envs/<name>.conda-lock.yml` next to each
  spec, pinned to `linux-64` and `linux-aarch64`.
- If a lockfile is present, `build.sh` stages it and the Dockerfile installs
  from it with `conda-lock install` (no solver). Otherwise it falls back to
  solving the yml directly ("free" mode) — handy while iterating.
- The lockfile is tracked; `.envspec/` (the staging copy) stays gitignored.

## Quarto

Add `quarto` (and, for Python chunks, `jupyter`) to the yml and the container
can render `.qmd` documents with R and Python chunks out of the box.

One wrinkle is handled for you: the conda-forge `quarto` package is split into
separate `deno`, `pandoc`, `esbuild`, `typst` and `dart-sass` packages, and its
launcher locates them via `QUARTO_*` environment variables that are normally
set by `conda activate`. Because this image uses a `current` symlink instead of
activation, the Dockerfile sets those variables explicitly (image `ENV`,
`~/.ssh/environment` and `.bashrc`). They are inert if `quarto` is not
installed. No action needed on your side — just add `quarto` to the yml.

## Positron (Remote SSH)

The container only allows login as **`dev`** (`PermitRootLogin no`, pubkey
only). The image already ships everything Positron's server bootstrap needs
(`curl`, `unzip`, `tar`, a standard glibc and `/etc/os-release` from the Debian
base), so it works out of the box — no Nix-style workarounds.

1. Connect as `dev` (the `~/.ssh/config` block above uses `User dev`).
2. **Do not** connect as `root`: `PermitRootLogin no` makes it fail with
   "Too many authentication failures".
3. The Remote Extension Host (REH) downloads into the shared
   `~/.positron-server` volume (already owned by `dev`).
4. In the terminal, `python` and `R` resolve to the environment you built (via
   the `current` symlink), **not** `base`. The Dockerfile rewrites `dev`'s
   `.bashrc` (miniforge3 ships a `conda activate base` there) to export
   `PATH=/opt/conda/envs/current/bin:...`.

## Production

Once the dev image is built, ship a tiny static site:

```sh
./prod.sh                                  # builds <project>:prod
docker run --rm -p 8080:80 <project>:prod  # serve it
# or
docker compose -f prod-compose.yml up -d
```

`prod.Dockerfile` renders the project with the *same* conda environment the dev
image carries (`quarto render`), then copies only `_site/` into an
`nginx:alpine` image. `prod.sh` reads the dev image tag from `.env` and swaps
in `.dockerignore.prod` (the prod build context is the repo source, not just
`.envspec/`).

## Notes and gotchas

- **macOS-exported envs.** Many book/tutorial env files are exported on macOS
  (`file://` URLs, `macosx_*_arm64` wheels, `appnope`/`xattr`). Strip those and
  keep only `name==version` pins that have Linux wheels.
- **Airflow** (2.x) needs its matching constraints file to resolve; if the pip
  solve fails, install with `--constraint`.
- **Kubernetes / Docker chapters** may need `kubectl`/`kind` and the Docker
  socket mounted; add those to the image/`docker-compose.yml` for that chapter.
- **Single port / single Positron volume.** Only one container runs at a time.
  Switch environments with `docker compose down` then `./setup.sh <other spec>`.
- **Non-root login.** The `dev` user is created with `useradd -p '*'` (the `*`
  shadow field allows pubkey login but not password). `sshd_config` disables
  `PasswordAuthentication` and `KbdInteractiveAuthentication`, so only
  `publickey` is offered.
- **R packages from GitHub.** `pak::pak("user/repo")` works inside the
  container, but is not declared anywhere — document it or move it to
  conda-forge as soon as you can.
- **Windows.** Run the scripts from **Git Bash** (ships with Git for Windows) or
  **WSL** — cmd/PowerShell do not run bash. `.gitattributes` forces LF so Git
  for Windows does not break the shebangs. `setup.sh` copies the SSH key from
  `$HOME/.ssh/id_ed25519.pub`; override with `SSH_PUBKEY=... ./setup.sh <spec>`
  if your key lives elsewhere.

## When copying into a project

These files are private: add the same entries to the project's `.gitignore`
(e.g. `/Dockerfile`, `/docker-compose.yml`, `/build.sh`, `/setup.sh`, `/lock.sh`,
`/prod.Dockerfile`, `/prod.sh`, `/prod-compose.yml`, `/entrypoint.sh`, `/.env`,
`/.dockerignore`, `/.dockerignore.prod`, `/.envspec/`). Keep your `envs/`
tracked (both the yml specs and their `.conda-lock.yml` files).
