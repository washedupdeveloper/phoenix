# Design

## D1. Not Den, not Gen — and what was actually verified

ADR-0004 rejected Den on three measured costs. The reference fleet (sini/nix-config) is
the framework author's own deployment, so its pinned den revision is the strongest
available test of whether those costs are still real. At `denful/den@2527e4d234cc4b0a85cdf8de1d60a28a00c44d5e`
— the revision in that repository's `flake.lock` on 2026-12-01 — the call sites are all
still present:

| ADR-0004 claim | What the source says at `2527e4d` |
| --- | --- |
| `builtins.fetchTarball` in `nix/lib/fx.nix:5` | `nix-effects = builtins.fetchTarball {` at line 5 |
| `builtins.fetchTarball` in `nix/lib/schema.nix:29` | `genSrc = builtins.fetchTarball {` at line 29 |
| `fetchTarball` in `nix/flake-packages.nix:4` | `compat = fetchTarball {` at line 4 |
| `systems = den.systems` at `modules/outputs.nix:26` | `systems = den.systems;` at line 24 |

**What that does and does not prove.** It proves the call sites are current. It does not
by itself prove that *evaluating* a Den-importing flake forces them — Nix is lazy, and a
`fetchTarball` sitting in a file on the import path may never be needed. The behavioural
evidence is ADR-0004's own measurement: importing `den.flakeModules.default` fetched seven
`gen-*`/`nix-effects` archives while `flake.lock` gained one node. That measurement was
taken by the author of the ADR, on this machine, and this change does not re-run it. It is
cited, not duplicated.

**A correction to the ADR's wording.** Den's `fetchTarball` calls carry a `sha256`, read
from a lock file *inside* Den (`nix/lib/fx.nix` reads `../../templates/ci/flake.lock`), and
`nix/flake-packages.nix` pins a short rev (`9100a0f`) directly in source. So the content is
fixed-output and reproducible **when the network is available**. The defect is narrower and
still disqualifying:

- the hash lives in a file inside Den, not in the consumer's `flake.lock`, so the consumer
  cannot see in its own lock what code it runs;
- a cold evaluation needs the network, which a locked flake otherwise does not;
- `flake-packages.nix` pins a rev in source, outside any lock at all.

"Not reproducible" was the wrong phrase. "Outside the consumer's lock, and not
offline-evaluable" is the accurate one.

**Rejected:** importing `den.flakeModule`, `gen-scope`, `gen-select`, `gen-schema`,
`gen-derive` or `gen-bind`. Den is the only distribution path for Gen, so the argument
applies to importing Den; the per-library refusals in D7 rest on separate grounds and say so.

## D2. Specificity is set inclusion, not cardinality

The first implementation of this change ranked a key by how many fields it fills and let the
larger count win. Review found the error with one case: against the target
`{ service = "a"; instance = "b"; role = "c"; machine = "m"; }`, the entries `a:b::` (two
axes) and `::c:` (one axis) both match, and counting returns `a:b::` — but the two constrain
*different* axes, so neither is closer. Counting is only correct on pairs that are already
nested, which is the one shape where it agrees with the lattice.

The resolver now compares **filled-field sets**:

- `a` is closer than `b` when it constrains every axis `b` does and at least one more
  (strict set inclusion);
- the winner is the single candidate that no other candidate dominates;
- more than one undominated candidate is an **ambiguity**, named in the error.

`rank` (the count) survives only as a display convenience and is documented as unusable for
ordering. Measured after the correction: `a:b::` vs `::c:` refuses, `a:::` vs `a:b::` vs
`a:b:c:m` resolves to the point, and the nested case yields exactly one undominated entry.

## D3. Selection, not set-merge

`resolve` picks one entry and returns it. It does not merge. Two reasons:

1. The module system merges *values* by priority; there is no way to give a whole module a
   priority without rewriting what is inside it. A resolver therefore cannot ask the module
   system to rank two modules and combine them.
2. The operation clan lacks is a *decision*. `selectExports` already returns the whole
   matching set — that is what it is for — and this file is not a replacement for it. Two
   matching scopes are not a set to merge; they are a question with two answers, and an
   error is the honest result.

## D4. Scope-aware aspects: the machine axis, and its honest reach

Measured: the machine evaluation sees **no** `machineName`/`machine`/`name` specialArg
(`_module.args` contains none of them) and no `clan.inventory.machines`; `config.networking.hostName`
is `"workstation"`. So the collector resolves on the machine axis, with
`target = { machine = config.networking.hostName; }`, and delivers a `lib.mkMerge` of the
selected modules through clan's existing `extraModules` seam. `clan.nix` is unchanged.

**What is exercised, and what is not.** With the registry as it stands — one aspect, one
global entry — the collector resolves and delivers, which is the seam working end to end
(`programs.nh.enable` and `nix.gc.automatic` come from it, asserted). What is *not*
exercised in production is ranking and ambiguity: on the machine axis only a key that fills
nothing (`:::`) and a key that fills the machine (`:::workstation`) can match a given
machine, so two entries are always nested and ambiguity is unreachable. Both are proven by
the unit group instead, and the first machine-scoped entry will exercise ranking.

**Rejected:**

- **A new `specialArgs.machineName`.** It would need a change in clan-core to thread, which
  violates "enhancing Clan, not replacing it".
- **One clan instance per tag.** That is clan's tag mechanism re-implemented, and it
  enumerates tags in `clan.nix`.
- **Keying aspects by clan service/instance.** The consumer is a machine, which has no
  service identity; a key that fills `service` can never match a machine target.

**Coupling, and its guard.** `hostName` is not the clan machine name by construction. The
suite already asserts they agree for every machine
(`test_host_name_matches_the_machine_name`, `system` group); that test is what makes this
key choice safe, and the collector's comment says so. If it were deleted, a machine-scoped
aspect would silently stop applying.

## D5. No `mkForce`, no warnings

`mkForce` on a list discards what other modules contributed — measured in the vm-sandbox
change, where forcing `environment.systemPackages` dropped the packages the test framework
adds for its own shell channel. The resolver contributes plain modules and never forces.

The gate fails on any evaluation warning (`test_no_nixpkgs_warning_is_emitted`), so an
unresolvable scope **throws** with the offending keys rather than warning. A warning would
either be fatal or be ignored; a throw names the conflict and stops.

## D6. The performance work is not adopted, and the falsifier is fixed

The gist's second part measures clan's evaluation hotspots (`O(S×M)` machine configs, `O(T×M)`
tag resolution, forced export evaluation) and proposes lazy scope graphs. Those numbers come
from a four-host, thirty-service fleet. This repository has **one machine and eight instances**;
resolution walks a handful of entries once per machine.

The first draft of this section proposed timing
`nix eval .#nixosConfigurations --apply builtins.attrNames`. That is a **decorative
falsifier**: `attrNames` forces the names of the output, never the configurations, so
resolver cost cannot appear in it by construction. Review caught it. The honest measurement
forces the configs:

```console
$ nix eval --strict .#nixosConfigurations \
    --apply 'cs: builtins.map (c: c.config.system.build.toplevel.drvPath) (builtins.attrValues cs)'
```

The arbitrary "20 machines" threshold is dropped with it: a threshold that a one-machine
repository can only cross after the event it guards against has already happened is not a
gate. The rule instead: if aspect resolution ever appears in an evaluation profile, revisit
— and `builtins.trace` on the resolver is how to find out.

## D7. Per-library disposition

| Library | Disposition | Ground |
| --- | --- | --- |
| `gen-scope` | **ranking idea only** | importing den fetches outside the lock (D1); `P*.I*` does not fit clan's product-shaped key (D2); ambiguity is unreachable at this scale |
| `gen-select` | refused | `lib.filterAttrs` + a predicate is the selector, and no caller needs composable selectors for one machine |
| `gen-schema` | refused | `lib.types.submodule`/`mkOption` are the contract system, and clan already generates JSON Schema |
| `gen-derive` | refused | this repository declares no `manifest.constraints`; a rule fixpoint has no violation to catch. (Stated as a fact about this repo, not as a claim about clan's validation.) |
| `gen-bind` | refused | clan already threads `specialArgs`, and `builtins.functionArgs` gives the missing-argument check |
| `den-diagram` | refused | another input to draw a picture `nix-topology` already renders |
| record / algebra | refused | `lib.mkMerge` and `lib.mkOverride` are the algebra |

The fetch argument is a claim about **importing Den**, not about each library. The refusals
above stand on their own grounds.

## D8. No exports consumer is claimed

An earlier draft called `resolve` an exports resolver. It is written against clan's key
format, but this repository declares no exports, so nothing is wired to `config.exports`.
Calling it one would be a caller invented to justify the code.

What it does have is one real consumer: the aspect registry. The unit group exercises the
export-shaped cases because they are the only way to reach multi-axis ambiguity, and it says
so — a test, not a caller.

## D9. `self.outPath`, and the corrected reason

The previous aspect call passed `flake = "/home/nixolotl/projects/phoenix"` — a hardcoded
path, wrong on another machine and wrong in a store build. The collector takes
`self.outPath`.

The first draft justified this by saying `./.` "depends on the evaluator's cwd". That is
false: a path literal resolves relative to the file that contains it, not the cwd. The
reason `self.outPath` is right is narrower — it is the flake's own answer for the tree being
evaluated, so it cannot disagree with what the build reads, and it needs no path literal in a
module that is imported from two places.

## D10. What the review changed

Two independent reviews were run against this design and the code, and both found defects
that the first pass missed. The dispositions:

| Objection | Verdict | What changed |
| --- | --- | --- |
| Ranking by count is not specificity (`a:b::` beats `::c:`) | **correct** | D2 rewritten; algorithm compares filled-field sets; two tests added |
| The `attrNames` falsifier forces nothing | **correct** | D6 rewritten with a `--strict` toplevel measurement; threshold removed |
| The gen refusals apply Den's fetch evidence per library | **correct** | D7 separates the import argument from the per-library grounds |
| `fetchTarball` with `sha256` is fixed-output, so "not reproducible" is wrong | **correct** | D1 corrected to "outside the consumer's lock, not offline-evaluable" |
| The `./.` rationale misstates path-literal semantics | **correct** | D9 corrected |
| Ambiguity is unreachable on the machine axis | **correct** | D4 states what is exercised and what is only tested |
| `hostName` is not the machine name | **correct** | D4 records the coupling and the test that guards it |
| Two models setting one option is the conflict a user hits | **accepted as a limitation** | recorded below; the module system owns it |
| Ship no resolver; use `selectExports` + a static overlap check | **rejected** | the brief asks for the mechanism and a worked implementation; the library is 110 lines, tested, and its unused half is labelled as such |

## Limitations, stated rather than hidden

- **Inter-aspect conflicts are the module system's.** Two aspects that set the same scalar
  merge by module order, not by aspect name. Aspects are expected to be disjoint; nothing
  enforces it.
- **Four-part arity is hard-coded** in `split`. A clan change to the key format fails at
  resolution time with a message, not at pin time.
- **A colon in a field value** would mis-split. Keys come from `buildScopeKey`, which
  rejects colons; the library does not re-check.
- **`null` in a target means unconstrained.** In a key it cannot occur (keys are strings),
  so the widening is limited to an explicit `null` the caller wrote.
- **A malformed key throws during filtering**, naming the key but not the aspect or registry
  it came from.
