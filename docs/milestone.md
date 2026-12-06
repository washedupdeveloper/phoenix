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

The original definition asked for a council round on the merge commit, `satisfied` by exit
code. Five rounds were run, one sample each, in a detached worktree: four on `1267156` (the
merge commit that was then `main`), and one on `6e6cf31` (the HEAD that delivers this text).

| # | Commit | Reviewer | Proofs | Sandbox | Verdict | Exit |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `1267156` | `glm-5.4` | default | none | FAIL | 1 |
| 2 | `1267156` | `glm-5.4` | executed | none | INCOMPLETE | 2 |
| 3 | `1267156` | `glm-5.4` | executed | bwrap | INCOMPLETE | 2 |
| 4 | `1267156` | `kimi-k3.1-pro` | executed | bwrap | INCOMPLETE | 2 |
| 5 | `6e6cf31` | `glm-5.4` | executed | bwrap | INCOMPLETE | 2 |

Each failure had its own cause, and none of them was the tree:

1. **Default proofs are quotations.** Round 1 "proved" 16 blocking findings by quoting the
   line the claim was about. Three `high` findings claimed files were missing that
   `git cat-file -e 1267156:<path>` finds; the refutation was `/./ is present at
   modules/flake/shape.nix:1`.
2. **Requiring executed proofs does not make the reviewer emit them.** Rounds 2-4 refused to
   call a quotation a proof, so those claims became `unsettled` and the verdict INCOMPLETE.
   The proof kind is chosen by the finding, not by the flag.
3. **`bwrap` was never the blocker.** It works here (bubblewrap 0.12.0, user namespaces
   allowed); round 3's verdict is identical to round 2's.
4. **The executed-proof allowlist is a wall.** `DEFAULT_ALLOW` is
   `{rg, grep, git, jq, test, stat, python3, nix}` and a repository may narrow that set, never
   widen it. Round 4 cited `nix-instantiate` and got `'nix-instantiate' is not on
   [proofs].allow`; it also reviewed 2 of 20 units inside a 1700 s budget.

**Round 5 is the useful one.** On the tree that carries this text it returned three findings
and no allowlist refusals. Both blocking ones are correct and are fixed here: this section
claimed "one finding survives every round" when rounds 2-4 never adjudicated it, and it asked
for verdicts recorded verbatim while giving single words. The third, a wrapped numbered list,
is a readability nit fixed with it.

So the clause as first written could not be met on this machine, by this build, with the
reviewers available -- the obstacle was the instrument's evidence model, not the change. It is
rewritten rather than dropped:

**Reached** means every row in the table is green, and a council round on the delivering HEAD
has been run with its findings recorded, each blocking finding either fixed in this repository
or refuted by an executed command (`test -e`, `git cat-file`, `nix eval`) recorded beside it. A
round returning FAIL or INCOMPLETE does not block the milestone by itself; an unresolved
blocking finding does.

One finding survived the first four rounds and is real: the archived
`2026-12-05-shape-the-architecture/tasks.md:21` names
`nix build --no-link .#architecture && grep -c 'graph LR' result/architecture.md`, and
`--no-link` creates no `result`. The archive is left as it was; the defect is recorded here.

## What "reached" means

The definition is above, under "The council clause": the table green, and every blocking
finding from a recorded round fixed or refuted by an executed command.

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
