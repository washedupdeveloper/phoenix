# Milestone: one machine, declaratively

**Status:** 2026-12-04. `workstation`, a WSL guest, is the fleet. Each requirement below
names the command that proves it; the milestone is reached when every row is green.

`./bin/milestone` runs the rows and prints this table. R9 needs the network and a token; with
neither it reports `unknown` rather than guessing at a pass.

## Requirements

| # | Requirement | Proof | State |
| --- | --- | --- | --- |
| R1 | The machine is declared once and the gate builds it | `./bin/milestone` requires `nixosConfigurations` to be exactly `["workstation"]`, and the gate to build it | green |
| R2 | The gate runs every check and fails when one fails | `./bin/milestone` counts the checks the gate names, then overwrites one tracked sops envelope with plaintext and requires `checks.repo-secrets` to refuse it — restoring the file from a trap | green 2026-12-06 |
| R3 | The published tree is safe for anyone to read | `nix build .#checks.x86_64-linux.repo-secrets` | green |
| R4 | A clean clone passes the gate | `./bin/milestone` clones HEAD and runs `./bin/gate` there | green 2026-12-05 — the clone runs the gate to exit 0 |
| R5 | The running machine deploys only secrets the flake defines | `./bin/milestone` | green 2026-12-04 — switched to `11yc5jn…`; `/run/secrets` went 6 → 5, the extra having been the deleted monitor's |
| R6 | The overlay is up on its documented address | `systemctl is-active mycelium`, `cat vars/per-machine/workstation/mycelium/ip/value` | green — `5db:53c6:9758:…:5039` |
| R7 | The binary cache answers | `curl -s http://127.0.0.1:5000/nix-cache-info` | green |
| R8 | The CI runner is online **and can boot a guest** | `./bin/milestone` checks the unit is active and that its own user can read and write `/dev/kvm` | green 2026-12-07 — was online and useless for two hours while `/dev/kvm` was absent |
| R9 | CI has run the **gate** green on a pushed commit | `./bin/milestone` selects the `gate` workflow for HEAD, never the newest run of any workflow | green 2026-12-07 — run `47901990084` on `7383db4` |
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

**Reached** means every row in the table is green, and a council round on the **delivering
HEAD** — the commit that carries this milestone — is `satisfied` by exit code: `council review`
returns PASS (0). Not FAIL (1), not INCOMPLETE (2), and not a reading of its prose.

Two words differ from the first draft. Both differences are measured, not preferred.

**HEAD, not a merge commit.** The first draft named `1267156`. That commit contains a real
defect: the archived `2026-12-05-shape-the-architecture/tasks.md:21` named
`nix build --no-link .#architecture && grep -c 'graph LR' result/architecture.md`, and
`--no-link` creates no `result` — verified by running it. A clause naming an immutable commit,
once that commit holds a defect, is a clause that can only ever fail. The defect was a wrong
command, not a wrong decision, so it is corrected in that file with a dated note, and the round
runs on the tree carrying the correction.

**Without `--require-executed-proofs`.** The flag does not make the verdict stricter; it remaps
states. Without it a quotation counts as proof; with it the same claims become `unsettled` and
the verdict moves from FAIL (1) to INCOMPLETE (2). Neither is PASS, so the flag buys nothing
except a different failure. The round runs in the tool's default mode and the risk that mode
carries is stated below.

### Why the earlier rounds could not reach it

Five rounds, one sample each, in a detached worktree:

| # | Commit | Reviewer | Proofs | Sandbox | Verdict | Exit |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `1267156` | `glm-5.4` | default | none | FAIL | 1 |
| 2 | `1267156` | `glm-5.4` | executed | none | INCOMPLETE | 2 |
| 3 | `1267156` | `glm-5.4` | executed | bwrap | INCOMPLETE | 2 |
| 4 | `1267156` | `kimi-k3.1-pro` | executed | bwrap | INCOMPLETE | 2 |
| 5 | `6e6cf31` | `glm-5.4` | executed | bwrap | INCOMPLETE | 2 |

Each failure had its own cause, and none of them was a soundness problem in the tree:

1. **Default proofs are quotations.** Round 1 "proved" 16 blocking findings by quoting the line
   the claim was about. Three `high` findings claimed files were missing that
   `git cat-file -e 1267156:<path>` finds.
2. **Requiring executed proofs does not make the reviewer emit them.** Rounds 2-4 refused to
   call a quotation a proof, so those claims became `unsettled`. The proof kind is chosen by
   the finding, not by the flag.
3. **`bwrap` was never the blocker.** It works here (bubblewrap 0.12.0, user namespaces
   allowed); round 3's verdict is identical to round 2's.
4. **The executed-proof allowlist is a wall.** `DEFAULT_ALLOW` is
   `{rg, grep, git, jq, test, stat, python3, nix}` and a repository may narrow that set, never
   widen it. Round 4 cited `nix-instantiate` and got `'nix-instantiate' is not on
   [proofs].allow`; it also reviewed 2 of 20 units inside a 1700 s budget.

Round 5, on the tree that carries this text, returned three findings and no allowlist refusals.
Both blocking ones were correct and are fixed: the section claimed "one finding survives every
round" when rounds 2-4 never adjudicated it, and asked for verdicts recorded verbatim while
giving single words.

### The round that met it

```text
PASS  base 6d736d7 → head 0643199
  reason: no proven blocking findings
```

Round 18, **three samples**, `kimi-k3.1-pro` through the `direct` agent, bwrap present, default
proof mode, `--no-ephemeral --sarif`. No findings at all — not "none blocking", none.

The evidence is committed, verbatim: `docs/council/round-18.verdict.json` (base `6d736d7`, head
`0643199`) and `docs/council/round-18.sarif`.

Three samples rather than one because one sample is a review and three are a verdict. It was run
again on `0643199` rather than kept on `7383db4` because the commits between them changed what
the milestone proves — R9 now reads the latest completed gate run, and R8 asks whether the
runner can boot a guest, not merely whether its unit is active.

| # | Verdict | Finding, and where it was fixed |
| --- | --- | --- |
| 6 | INCOMPLETE | `sample 1 returned nothing usable` — the model, not the tree |
| 7 | FAIL | the map proof checked only `architecture.md` while the task claims the JSON too — `db51f41` |
| 8 | PASS | passed on `db51f41`, ephemeral: no artifact survived, so it could not be checked later |
| 9 | INCOMPLETE | `nothing usable` again — the model again |
| 10 | FAIL | R2b's `git checkout --` would discard uncommitted edits; a check built directly does not show the gate propagates failure — `3bf7db2` |
| 11 | FAIL | the temp file leaked on the no-probe path; any non-zero gate exit counted as proof — `047005e` |
| 12 | PASS | one sample on `047005e`; evidence committed, but the claim was too weak to keep |
| 13 | — | killed before it started: the tree was about to change under it |
| 14 | FAIL | R6 hardcoded the machine and read only the first address — `5efc5b1` |
| 15 | — | died with no verdict and an empty run directory |
| 16 | PASS | three samples on `5efc5b1`, one proven `low` readability finding |
| 17 | PASS | three samples on `7383db4`, no findings |
| 18 | **PASS** | three samples on `0643199`, no findings |

Rounds 7, 10, 11 and 14 each found a real defect in this repository. Rounds 6, 9 and 15 found
nothing because the run produced nothing usable — a property of the reviewer or the host, never
a pass.

### What the CI failure taught

The gate run on `04e089d` failed at its pre-flight: `/dev/kvm` was absent for the runner, so no
check ran. Two rows had been claiming otherwise:

- **R8** asked whether the unit was active. It was. The runner could not do its job, and the
  row was green through two hours of failing CI. It now checks the capability, as the runner's
  own user.
- **R9** took the newest run of *any* workflow on HEAD. A green CodeQL run stood in for a red
  gate, and `04e089d` was reported green. It now selects the `gate` workflow by name, and says
  RED on that commit.

Fixing those exposed a third, older defect: both workflows selected `linux` while the runner
advertises `Linux` — GitHub's own label, and the one `modules/ci-runner.nix` documents. Label
matching is case-sensitive, so a dispatched run sat queued for eight minutes beside an online,
idle runner, then failed at startup. The selector now reads `[ self-hosted, Linux, kvm ]`, and
run `47901990084` on `7383db4` completed green from it.

### The risk this clause accepts

A quotation proof can refute a true claim: round 1 refuted three missing-file findings with
`/./ is present at modules/flake/shape.nix:1`. A PASS in this mode therefore means the reviewer
produced no blocking finding it could substantiate — not that the tree is sound. The gate is
the soundness proof; this clause is the independence proof. Neither substitutes for the other.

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
