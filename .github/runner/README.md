# Bench machines

The cycle benchmarks of [`bench.yml`](../workflows/bench.yml) run on
self-hosted machines, one job per machine. Each machine runs a GitHub Actions
runner that advertises a `bench-<microarchitecture>` label, such as
`bench-skylake`, and the workflow runs its benchmark on every machine of its
list. This document is how to set one up and keep it running.

The EasyCrypt proofs ([`proofs.yml`](../workflows/proofs.yml)) and the checks
([`checks.yml`](../workflows/checks.yml): constant-time, extraction, KAT and
memcheck) run on GitHub-hosted runners and need no machine.

## How a machine runs its jobs

This directory holds everything the machine runs:

- [`Dockerfile`](Dockerfile): a small image with the runner agent and basic
  system tools (git, curl, jq, taskset). The build toolchain is not in it.
- [`run-runner.sh`](run-runner.sh): the supervisor. It builds the image, then
  loops: each iteration starts one container with `docker run --rm`, in which
  the agent registers as ephemeral, serves exactly one job and exits. The
  container is removed with its whole filesystem and the next job gets a new
  one. Nothing a job did survives it, in `$HOME` or in `_work`.
- [`entrypoint.sh`](entrypoint.sh): inside the container, mints a short-lived
  registration token from the PAT, registers the agent and hands over to it.
  The PAT itself never reaches the agent.
- [`job-started.sh`](job-started.sh): a pre-job hook of the agent that refuses
  every job of a fork's pull request but the one a maintainer started with the
  label `safe to test` (see [Security model](#security-model)).
- [`runner@.service`](runner@.service): a systemd user unit that keeps the
  supervisor running across crashes and reboots.

The toolchain (jasminc and the pinned C compiler of `devShells.bench` in the
repo's `flake.nix`) comes from `nix develop`, served by the host's Nix store
shared read-only into the container (`MOUNT_NIX=1`). The store persists on the
host, so a warm job gets its toolchain in seconds; a jasmin or compiler bump
changes `flake.lock`, never the image. Nothing is cached on the GitHub side.

## Installation

The steps below set up one machine. They assume a Linux x86-64 host with
systemd (Debian or Ubuntu), root access for the one-time steps, and outbound
network access to github.com. Steps 1 to 4 run as root (or with sudo), the
rest as the runner user.

### 1. The runner user

Create a dedicated unprivileged user that owns the runner and nothing else,
and let its systemd user session run without a login:

```
useradd -m -s /bin/bash ghrunner
loginctl enable-linger ghrunner
```

### 2. Rootless Docker

The supervisor runs the job containers with the runner user's own Docker
daemon, so that no job runs under root's. Install Docker and its rootless
extras from [Docker's repository](https://docs.docker.com/engine/install/)
(the distribution's `docker.io` package lacks them), then set the daemon up
as the runner user ([rootless mode](https://docs.docker.com/engine/security/rootless/)):

```
apt-get install -y docker-ce docker-ce-cli containerd.io docker-ce-rootless-extras uidmap dbus-user-session
```

```
# as ghrunner (machinectl shell ghrunner@, or ssh: su - leaves out the user session)
dockerd-rootless-setuptool.sh install
systemctl --user enable --now docker
docker context use rootless
docker run --rm hello-world
```

The container needs neither `--privileged` nor the Docker socket, and the
supervisor grants neither.

### 3. Multi-user Nix

Install Nix in daemon mode, as root, with the upstream installer:

```
sh <(curl -L https://nixos.org/nix/install) --daemon
```

The Debian `nix-bin` package does not fit: its Nix lives outside `/nix` and
its socket is group-gated, and the container expects `/nix` and the daemon
socket at their standard paths. The supervisor bind-mounts `/nix` read-only
into the container and the daemon socket read-write, so builds go through the
host daemon: the store stays root-owned and a job cannot alter the toolchain
of later jobs.

### 4. CPU frequency

The benchmark counts cycles with `rdtsc`, which ticks at a fixed rate: the
counts are core cycles only if the core runs at that rate, so the governor
must be `performance` and turbo must be off. The workflow cannot do it (no
root in CI): set it once on the host, and make it persistent, for instance
with a unit:

```
# /etc/systemd/system/bench-frequency.service
[Unit]
Description=CPU frequency settings for the cycle benchmarks

[Service]
Type=oneshot
ExecStart=/usr/bin/cpupower frequency-set -g performance
# Intel (intel_pstate). On AMD (acpi-cpufreq), instead:
#   /bin/sh -c 'echo 0 > /sys/devices/system/cpu/cpufreq/boost'
ExecStart=/bin/sh -c 'echo 1 > /sys/devices/system/cpu/intel_pstate/no_turbo'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
```

```
apt-get install -y linux-cpupower
systemctl enable --now bench-frequency
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor   # performance
cat /sys/devices/system/cpu/intel_pstate/no_turbo            # 1
```

The report of every run states both in its Environment block (`freq
governor: performance`, `turbo: off`); a machine that reads otherwise gives
numbers that depend on its load.

### 5. The checkout

As the runner user, clone the repository. The machine runs only the files of
this directory from it, so the clone can be shallow:

```
git clone --depth 1 https://github.com/formosa-crypto/formosa-libjade.git ~/formosa-libjade
```

### 6. The access token

The supervisor needs a GitHub token able to create runner registration
tokens for the repository: a fine-grained personal access token with the
permission "Administration: write" on this repository only, or a classic one
with the `repo` scope. It is used only to mint short-lived registration
tokens (`entrypoint.sh`) and is dropped from the environment before the
agent starts. Note its expiry date: the runner stops registering when the
token expires.

### 7. The instance

A runner instance is a name, a label and an env file. Write the env file
(`~/.config/<instance>/env`, read by the unit `runner@<instance>`), with the
machine's microarchitecture in the label:

```
mkdir -p ~/.config/bench-runner
cat > ~/.config/bench-runner/env <<'EOF'
REPO=formosa-crypto/formosa-libjade
ACCESS_TOKEN=<the token of step 6>
LABELS=bench-skylake
NAME=bench-runner
MOUNT_NIX=1
EOF
chmod 600 ~/.config/bench-runner/env
```

The variables, all of them, are documented in the header of
[`run-runner.sh`](run-runner.sh). `CPUSET` pins the container to given CPUs;
leave it unset unless the host delegates the `cpuset` controller to user
services (Ubuntu does, Debian needs a `Delegate=cpuset` drop-in for rootless
Docker): the benchmark pins itself with `taskset` to the core of highest
maximal frequency anyway.

Install the unit, with `ExecStart` pointing at the checkout, and start it:

```
mkdir -p ~/.config/systemd/user
sed 's|^ExecStart=.*|ExecStart=%h/formosa-libjade/.github/runner/run-runner.sh|' \
  ~/formosa-libjade/.github/runner/runner@.service > ~/.config/systemd/user/runner@.service
systemctl --user daemon-reload
systemctl --user enable --now runner@bench-runner
journalctl --user -u runner@bench-runner -f
```

The first start builds the image (a few minutes), then the log reads
`supervising ephemeral runner 'bench-runner' (fresh container per job)` and
the agent's `Listening for Jobs`.

### 8. Check

The runner is listed, with its label, in the repository's Settings, Actions,
Runners, or with:

```
gh api repos/formosa-crypto/formosa-libjade/actions/runners \
  --jq '.runners[] | "\(.name) \(.status) \([.labels[].name] | join(","))"'
```

Then add the label to the machines of the workflow and to actionlint's
configuration, in one pull request:

- `RUNNERS` in the `earlier` job of [`bench.yml`](../workflows/bench.yml);
- `self-hosted-runner.labels` in [`actionlint.yaml`](../actionlint.yaml).

The run of that pull request benchmarks on the new machine. Its report, in
the job summary, has an Environment block: check the CPU model, the pinned
core, `freq governor: performance` and `turbo: off`. The first job builds the
toolchain in the host's store, which takes a while; the later ones find it
there. Once merged, the machine's results go to `data/bench/<label>/` in the
results repository, and the dashboard shows them.

## Operations

- **Logs**: `journalctl --user -u runner@<instance> -f` as the runner user.
  The agent's log of a job is in the container, gone with it; the job's log
  is on GitHub.
- **Restart**: `systemctl --user restart runner@<instance>`. The supervisor
  rebuilds the image at every start, so a restart after `git pull` in the
  checkout is how a change to this directory reaches the machine. A restart
  during a job kills that job's container; the job fails on GitHub and is
  not retried.
- **Store size**: the host's Nix store keeps every toolchain ever built.
  `nix-collect-garbage --delete-older-than 30d`, as root, now and then.
- **Several instances**: one host can serve several instances, each with its
  own env file and a distinct `NAME` (the supervisor removes the container of
  its name at every iteration, so two instances with one name kill each
  other's jobs). Two instances benchmarking at once disturb each other's
  cycle counts: a bench machine runs one.
- **Token expiry**: the log reads `failed to mint registration token` and no
  runner is listed. Replace `ACCESS_TOKEN` in the env file and restart.
- **Nothing persists in the agent by design**: do not add a volume for `$HOME`
  or `_work` to carry anything between jobs. The shared store is the only
  state jobs share, through the host's Nix daemon only.

## Security model

A self-hosted runner executes job code on your machine, so on a public
repository it is a remote code execution vector. The bench workflow and the
runner are built to contain that:

- **No unreviewed fork code runs** (the primary defense). A PR from a branch
  of this repo runs on every push, with its own version of the workflow
  (`pull_request`, gated on `head.repo == this repo`): a change to the CI
  tests itself, and its author, a collaborator, can push code to these
  machines anyway. A fork's PR runs only when a maintainer, once the PR is
  reviewed, adds the label `safe to test` (only members with triage or write
  access can label): the `labeled` event runs the workflow as it is on main
  (`pull_request_target`) at the commit the PR had then. A push to the fork
  removes the label ([safe-to-test.yml](../workflows/safe-to-test.yml)), so
  new commits wait for a new review and a new label. Before labelling, check
  that the PR's head is the commit you reviewed.
- **The runner refuses forks too.** A fork's PR can add or edit a workflow
  (`on: pull_request`) that targets these machines. The repository requires
  a maintainer's approval before any workflow run of a fork's PR (the
  Actions setting "require approval for all outside collaborators"), but an
  approval is one click, and the runner does not rely on it. The image's
  pre-job hook,
  [job-started.sh](job-started.sh), fails every job of a fork's pull request
  except the `pull_request_target` runs started by the `safe to test` label,
  and every event other than a push, a manual run or a pull request, before
  the job's first step.
- **A fork can't weaken the gate.** The labelled runs use the workflow file of
  main (`pull_request_target`), not the PR's copy, so a fork's PR cannot edit
  the gate or steps to bypass these checks. (It can still change the `src/`
  and `bench/` code we build and run: that is what the label and the review
  above contain.) Its own `pull_request` runs may drop the gate, but they get
  no secrets and a read-only token, and these machines refuse them.
- **Nothing to exfiltrate.** A `pull_request_target` job runs in the trusted
  base context and could read `secrets.*` by default, but the jobs that run
  the checked code reference no secrets and have a read-only `GITHUB_TOKEN`
  (`contents: read`, plus `actions: read` to fetch artifacts), so checked-out
  code has nothing sensitive to steal. The one secret, the deploy key of the
  results repo, is only used by the publish job, on a GitHub-hosted runner,
  which runs no checked code.
- **No forged reuse.** A run reuses the results of an earlier run on the same
  tree through marker artifacts; only the markers of runs on this repo's own
  branches count, since a fork's PR can upload an artifact of any name.
- **The event is allowed by a policy of the repository.** GitHub's default
  Actions policy blocks `pull_request_target` in public repositories (since
  2026-12-02; a blocked run ends in `startup_failure` before any job). The
  repository's Actions policy "pull_request_target of the fork gate"
  (Settings, Actions, Policies) allows the events push, pull_request,
  pull_request_target and workflow_dispatch for bench.yml, checks.yml,
  proofs.yml and safe-to-test.yml, and nothing else. A new workflow that
  uses `pull_request_target` must be added to it, and a new event used by
  one of these four too.
- **Nothing persists but the store.** One fresh container per job, and the
  PAT dropped before the agent starts: a job leaves nothing to the next one
  in the runner. The host's Nix store is mounted read-only and written only
  through the host's Nix daemon, which adds paths and never changes one: a
  job can add to the store, not alter the toolchain of later jobs.

Rules for the maintainers:

- Only collaborators push branches to the repo: review who has write access.
- Add `safe to test` to a fork's PR only after reading all of its changes: the
  label lets that code run on these machines.
- Do not relax the `head.repo == this repo` gate or the label check unless
  you fully accept arbitrary code execution on these machines.
- Restrict the machines' network egress to what the jobs need (GitHub, the
  Nix caches and the Git hosts of the submodules).

## What the bench workflow runs

Per matrix job, one per machine: checkout with submodules (the reference
implementations of `bench/third_party/`), the toolchain (`nix develop
.#bench` against the shared host store), `make -C src` and `make -C bench
libs`, `make -C bench test` (the KAT gate: every backend must agree with the
known answers before anything is timed), `make -C bench report`, and the
report appended to the job summary. The core to pin is auto-selected (the
core of highest maximal frequency); override per run with the Makefile's
`CPU=` if needed.
