# Milestone: one machine, declaratively

**Status:** 2026-12-04. `workstation`, a WSL guest, is the fleet. Each requirement below
names the command that proves it; the milestone is reached when every row is green.

`./bin/milestone` runs the local rows and prints this table. Two rows cannot be run here —
CI needs a runner and a push — and it reports them as `unknown` rather than guessing.

## Requirements

| # | Requirement | Proof | State |
| --- | --- | --- | --- |
| R1 | The machine is declared once and the gate builds it | `./bin/gate` includes `nixos-workstation` | green |
| R2 | The gate runs every check and fails when one fails | `./bin/gate` prints `31 checks`; a planted plaintext secret makes it exit 1 | green 2026-12-04 |
| R3 | The published tree is safe for anyone to read | `nix build .#checks.x86_64-linux.repo-secrets` | green |
| R4 | A clean clone passes the gate | `git clone … /tmp/c && cd /tmp/c && ./bin/gate` | green 2026-12-04 — 31 checks, 9 of them built in the clone |
| R5 | The running machine is this flake's HEAD | `sudo find -L /run/secrets -type f` equals the committed secret list | **red** — still carries `mosquitto-plant-monitor`, that group was removed 2026-12-02 |
| R6 | The overlay is up on its documented address | `systemctl is-active mycelium`, `cat vars/per-machine/workstation/mycelium/ip/value` | green — `5db:53c6:9758:…:5039` |
| R7 | The binary cache answers | `curl -s http://127.0.0.1:5000/nix-cache-info` | green |
| R8 | CI runs the gate on every push to `main` | `gh run list` shows `gate` green on HEAD | **red** — runner inactive, no run since 2026-11-28 |
| R9 | The work is on `main` | `git rev-list --count origin/main..HEAD` is 0 | **red** — 47 ahead |

## What is left, in order

1. **R9** — push the branch, open the pull request, merge (owner).
2. **R5** — `sudo nixos-rebuild switch --flake .#workstation` (owner; it changes the running
   machine). After it, `/run/secrets` no longer contains the deleted monitor's secret.
3. **R8** — the runner registration: `services.github-runners.gate` needs the prompted token
   var, which clan cannot generate without a terminal. Then the next push runs the gate.
4. **R4** — re-measure after 1–3; it is the only requirement that is not a local claim.

## What "reached" means

Every row green, and a council round on the merge commit `satisfied` — by exit code, never
by reading its prose.

## A trap this milestone inherits, recorded so it cannot repeat

`nix flake check` is not this repository's gate. On Nix 2.35 with flake-parts it evaluates
every check, prints `running 0 flake checks` and exits 0: success while running nothing.
Measured 2026-12-04 on a minimal flake-parts flake (`running 0`) and on a bare flake with
the same check (`running 1`), so it is the flake-parts shape that trips it, not this
repository.

It had been the gate, the pre-commit hook and the CI step, which is why commits before that
date were unchecked — including the ones that reported "all checks passed" for hours of
this session. `./bin/gate` replaces it: it names every check and lets one `nix build` resolve
them, fails on any, and refuses to report success when it finds no checks at all. A
drvPath list was tried first and is a second false green — the eval cache returns it stale
on a dirty tree, so the gate built a previous commit's derivations and passed.

## CI, in one paragraph

The workflow runs `./bin/gate` on a self-hosted runner because the e2e tier needs `/dev/kvm`,
which a hosted runner lacks. `pull_request` is deliberately absent: GitHub runs a
`pull_request` workflow from the PR's merge commit, so a fork that edits `gate.yml` deletes
its own guard, and this repository is public. What remains in the tree — `permissions:
contents: read`, a pinned `actions/checkout` with `persist-credentials: false`, and no
`--accept-flake-config` — constrains honest runs, not an attacker-authored file. Fork-safe
PR CI needs the repository's fork-approval policy, which no file can assert.
