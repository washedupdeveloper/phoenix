# Milestone: one machine, declaratively

**Status:** 2026-12-04. `workstation`, a WSL guest, is the fleet. Each requirement below
names the command that proves it; the milestone is reached when every row is green.

`./bin/milestone` runs the rows and prints this table. R9 needs the network and a token; with
neither it reports `unknown` rather than guessing at a pass.

## Requirements

| # | Requirement | Proof | State |
| --- | --- | --- | --- |
| R1 | The machine is declared once and the gate builds it | `./bin/gate` includes `nixos-workstation` | green |
| R2 | The gate runs every check and fails when one fails | `./bin/gate` prints the checks it ran and exits 1 on the first failure; a planted plaintext secret makes it exit 1 | green 2026-12-04 |
| R3 | The published tree is safe for anyone to read | `nix build .#checks.x86_64-linux.repo-secrets` | green |
| R4 | A clean clone passes the gate | `./bin/milestone` clones HEAD and runs `./bin/gate` there | green 2026-12-05 — the clone runs the gate to exit 0 |
| R5 | The running machine deploys only secrets the flake defines | `./bin/milestone` | green 2026-12-04 — switched to `11yc5jn…`; `/run/secrets` went 6 → 5, the extra having been the deleted monitor's |
| R6 | The overlay is up on its documented address | `systemctl is-active mycelium`, `cat vars/per-machine/workstation/mycelium/ip/value` | green — `5db:53c6:9758:…:5039` |
| R7 | The binary cache answers | `curl -s http://127.0.0.1:5000/nix-cache-info` | green |
| R8 | The CI runner is online | `systemctl is-active github-runner-workstation-gate` | green 2026-12-05 — registered, *Listening for Jobs* |
| R9 | CI has run the gate green on a pushed commit | `./bin/milestone` queries the API for a green run on HEAD | green 2026-12-06 — run `47644686735` on `b0b4325` |
| R10 | The work is on `main` | `git rev-list --count origin/main..HEAD` is 0 | green 2026-12-06 — merged as `b0b4325` |

## How the last rows were closed

R10 was merged as `b0b4325`; R9 is now measured rather than assumed -- `./bin/milestone`
asks the API for a green run on HEAD and reports `unknown` when it cannot.

The first real CI run, `47511470316`, printed `gate: 31 checks on x86_64-linux`. Getting
there exposed two defects that only CI could find, both fixed:

- the runner unit hides `/dev/kvm` (`PrivateDevices = true`, closed device policy), so the
  pre-flight failed before any check ran;
- `./bin/gate` used `jq`, which is not on the runner's PATH, so it found no checks and
  refused to report success -- the guard working, not a silent pass.

The runner's token was generated on 2026-12-05 and its first switch exposed a defect worth
recording: the vars generator named `github-runner-gate.service` while the unit is
`github-runner-workstation-gate.service`, so activation started the real unit and then
failed on the missing one. The switch exited 4 while the generation had already been
written and the runner had registered. One `let` binding now names it once.

R4 was measured on a clean clone (`git clone` → `./bin/gate`: 31 checks, 9 built there, exit
0). R5 was closed by a switch on 2026-12-04.

## The council clause

The definition below also asks for a council round on the merge commit, `satisfied` by exit
code. It has **not** been run. Measured 2026-12-06:

- `council doctor` reports `fail bwrap -- not on PATH`, and a review is refused without
  `--no-sandbox`;
- the `hermes` adapter answers a 44.5 s probe, but a review creates no run directory and
  prints nothing for 500 s — twice, on a detached worktree at `1267156`;
- the `direct` adapter reports `not installed or not executable` once
  `COUNCIL_DIRECT_MODEL`, `COUNCIL_DIRECT_API_KEY` and `COUNCIL_DIRECT_BASE_URL` are set.

Closing it needs the `direct` extra built, or `bwrap` on PATH. Until one of those is true,
the table is green and the definition is not met.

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
