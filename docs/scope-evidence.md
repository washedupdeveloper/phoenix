# Scope-aware aspects and the broker removal: the evidence

Two changes landed on `feat/scope-aspects-and-no-broker` between 2026-12-02 and
2026-12-03 — one that removes the MQTT broker, one that resolves aspects by scope. Both
are archived. This page is the evidence table for the pair: every row was run against the
tree as it stands, and the rows that fail say so.

Nothing here is a claim about the running system. The workstation has not been switched,
so the generation it boots is older than every commit below.

## What the tree proves

| # | Claim | Command | Result |
| --- | --- | --- | --- |
| R1 | The broker is gone from the machine | `nix eval …workstation.config.services.mosquitto.enable` | `false` |
| R2 | It has no listeners | `…services.mosquitto.listeners` | `[ ]` |
| R3 | Its port is not open | `…networking.firewall.allowedTCPPorts` | `[22, 9651]` |
| R4 | Every deleted surface is absent | `test -e` over the module, microVM dir, check, proof script, docs page | all absent |
| R5 | The `microvm` input left with it | `grep -c microvm flake.nix` | `0` |
| R6 | Nothing outside the change records names it | `grep -rl mosquitto modules/ docs/ flake.nix clan.nix tests/` | `0` files |
| R7 | Specificity is set inclusion, not a count | `resolve` on `a:b::` against `::c:` | refused (throws) |
| R8 | A closer scope wins | `resolve` on `:::` against `:::workstation` | `"s"` |
| R9 | A null axis is refused when it is read | `resolve` with `{ machine = null; }` and a key that fills it | refused (throws) |
| R10 | A wildcard-only registry answers it | `resolve` with `":::"` only | `"global"` — the documented limitation |
| R11 | "Closest" is defined once | `grep -c maximalOf lib/scope.nix` | `4` (definition, `maximal`, `resolve`, export) |
| R12 | The false header claim is gone | `grep -c 'carries every' modules/aspects.nix` | `0` |
| R13 | A machine-scoped key is refused by name | `machineScopedKeys` on a registry holding `:::workstation` | `[":::workstation"]` |
| R14 | The gate still covers what it did | `nix eval …checks.x86_64-linux \| length` | `31` checks (30 before, +`aspects`) |
| R15 | The full gate passes at HEAD, clean tree | `nix flake check --keep-going` | `GATE_EXIT=0`, all checks passed |
| R16 | The change records validate | `nix run .#openspec -- validate --all --strict` | 7 passed, 0 failed |
| R17 | Nothing is uncommitted | `git status --porcelain` | 0 lines |

## What is not proven

| Gap | Why it stands |
| --- | --- |
| The removal on the running machine | Not switched. `systemctl is-active mosquitto` would report the *generation*, not the tree; `nixos-rebuild switch` then `ss -ltnp \| grep 1883` is the check. |
| A per-machine aspect | Unimplementable here. Measured across four seams — no machine-name `specialArg`, `inventory` is a config option, `_module.args` is inside the fixpoint, `selectExports` delivers variants only. ADR-0005. |
| Ambiguity between two matching scopes | Unreachable in production: one aspect, one global key. Proven by unit tests only. |
| `bin/sandbox-vm` | "NOT SHIPPED" while `openspec/changes/vm-sandbox/tasks.md` ticks 3.1/3.2. Pre-existing, untouched by this work, and still open. |

## The reviews

Three instruments, and what each was worth.

**The council, first run** — `council review --base d385b5e --include lib/scope.nix
--samples 1` on `885e135`: **FAIL**, three findings, all `proof_strength: static`. All
three were real. Fixed in `1772423`.

**The council, convergence run** — `--base 885e135 --samples 2` on the fix, 25 minutes,
two samples that agreed on both substantive findings: **FAIL**, four distinct claims.
Both medium findings were the *null-axis* consequence, which turned out to be a symptom of
the larger defect below. Fixed in `f10709f`.

**Ergo as adjudicator** — $0.177, no verdict from the two realistic calls:

| Call | Prompt | Tokens | Outcome |
| --- | --- | --- | --- |
| 1 | 28 KB diff | 30,000, all reasoning | `content` empty, `finish: length` |
| 2 | 15 KB of source | 40,000, all reasoning | degenerated into a repetition loop, no answer |
| 3 | decision-shaped question | 9,684 (9,522 reasoning) | answered, `finish: stop` — **1 of 3 findings correct** |

The third call is the only defensible use of that model here: it held the one real finding
and refuted the two cosmetic ones on the wrong grounds, having been shown an excerpt rather
than the file. **$0.156 of $0.177 bought no answer**, and the honest summary is that the
council plus a gate outperformed the expensive model on this task.

**What the reviews found that the gate could not.** Two of the defects — the false comment
promising `null` meant "unconstrained", and the archived claim that one instance carries
every machine's variant — are prose. `nix flake check` has no check for prose, and both
passed a green gate. So did the recursion: the registry held one global key, so a machine
evaluation never read the machine axis. **A green gate over a collection holding only the
default case proves nothing about the parameterised path**, which is now a rule in the
`openspec` and `codebase-design` skills.

## Cost

| | |
| --- | --- |
| Council | 3 samples across 2 runs, ~38 minutes wall clock, cents of DeepSeek |
| Ergo | $0.177 |
| Gate runs | 10, one failing build each until the last two went green |

## Where the work lives

```text
885e135          feat(scope): resolve aspects by scope, and drop the MQTT broker
1772423           fix(scope): refuse a null target axis, and stop parsing twice
f10709f           docs(scope): record why scoped aspects recurse, and share the maximality rule
14fd3ef           docs(openspec): open the change that must make scoped aspects real or admit they are not
a2a285f           feat(aspects): refuse a machine-scoped key by name, and record why one is impossible
```

Archived changes: `2026-12-02-drop-mqtt-broker`, `2026-12-02-add-scope-resolution`,
`2026-12-03-machine-scoped-aspects`. Decisions in `docs/adr/0004-den-and-gen.md` and
`docs/adr/0005-scoped-aspects.md`. The one open change is `vm-sandbox`, which predates this
work.
EOF
