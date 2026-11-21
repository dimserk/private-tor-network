# AGENTS.md

## Setup and commands

- Requires Docker with Compose, Python 3.12 and Pipenv. `make install` installs Python dependencies, builds the local `testing-tor` image, and creates the external Docker network and volume named `testing-tor`.
- `compose.yaml` has no `build:` section. After changing `docker/`, rebuild with `docker build -t testing-tor docker` before starting nodes.
- Run the CLI from the repository root with `pipenv run python cli/main.py ...` (or inside `pipenv shell`). Use `make compose-up` for the fixed Compose network; it runs `docker compose up -d --wait`.
- `make lint` formats `cli/` in place with Black (`--line-length=160`) and isort; it is not a read-only lint check.

## Architecture and operational constraints

- `cli/main.py` is the Typer entrypoint, `cli/container.py` creates Docker containers, and `cli/status.py` stores the CLI inventory in the gitignored `cli/status.json`. CLI network operations only know containers listed there, not Compose containers.
- `docker/entrypoint.sh` builds `/etc/tor/torrc` from `docker/torrc.base` plus role fragments. Directory authorities register through the shared `/status/dir-authorities`; preserve the entrypoint wait and Compose `prepare` dependency so nodes cannot start with an incomplete authority list.
- Every writer to `dir-authorities` must serialize through `/status/dir-authorities.lock` (`flock`); use atomic rename for read-modify-write updates so concurrent CLI and Compose operations cannot lose records or expose partial files.
- CLI and Compose deliberately share the exact network/volume name `testing-tor`. Compose uses fixed IPs `10.5.0.10`–`10.5.0.21`; CLI allocation starts at `.32`. Update the Makefile, CLI and Compose together when renaming or renumbering these resources.
- Compose provides 3 authorities, 7 relays and 2 exits; clients and hidden services are added through the CLI. `prepare` removes only stale Compose authority records by comparing fingerprints and must preserve CLI records.
- Compose node keys and bootstrap markers live in `*-data` volumes; generated configuration lives in `*-config`. `docker compose down -v` does not remove the external status volume. Use `make compose-nuke` for interactive full cleanup, and do not remove `testing-tor` while other containers use it.
- `make nuke` and `make compose-nuke` are separate cleanup paths for CLI and Compose resources respectively.

## Verification

- There is no automated test suite or CI configuration. For focused static checks run `bash -n docker/*.sh`, `docker compose config --quiet` and `git diff --check`.
- Runtime verification requires Docker: rebuild the image, run `make compose-up`, then inspect `docker compose ps` and logs. Startup waits for all three Compose authorities and a usable consensus. Use `make compose-down` to stop containers while preserving volumes.
