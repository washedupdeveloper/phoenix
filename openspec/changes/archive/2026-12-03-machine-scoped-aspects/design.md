# Design

## D1. The cycle, stated precisely

```text
config.programs.nh.enable
  -> _module.freeformType            (submodule type-check)
  -> modules/aspects.nix             (the collector's definitions)
  -> the machine name                (whatever the collector reads)
```

`_module.freeformType` forces the definitions a module contributes. A collector whose
*definitions depend on which module it selects* therefore cannot read anything derived
from `config`, because `config` is what is being computed.

Three shapes were measured on 2026-12-03, all `error: infinite recursion encountered`:

| Shape | Reads | Result |
| --- | --- | --- |
| `mkMerge (map … (selected))` — select in the body | `config.networking.hostName` | recurses |
| `mkIf (scope.candidates …) (scope.resolve …)` per entry | `config.networking.hostName` | recurses |
| the same, with the name as `_module.args.scopeMachine` | a module argument | recurses |

The third is the informative one: it reads no option at all, yet still cycles, because
`_module.args` is itself part of what the fixpoint assembles. `evalModules` in isolation
accepts `mkIf` on `config.networking.hostName` and returns the guarded value, so the
mechanism is sound in general — the collision is with this graph.

## D2. What "works" must mean

A mechanism is only correct if this test passes: **add a `":::workstation"` entry to the
registry, evaluate `nixosConfigurations.workstation`, and see that entry's module land
while the global one is dominated.** That case has never once been executed; it is the
acceptance test of this change, and it is the reason the defect shipped.

A unit test on `lib/scope.nix` cannot substitute: resolution was already correct. The
failure is where the collector is evaluated, which only a machine evaluation can show.

## D3. Candidate 1 — an inventory value

`inventory.machines.workstation` exists and its attribute name *is* the machine name.
Whether a module can read it without `config` depends on how clan injects inventory; if the
read goes through `config.clan.…`, it cycles for the same reason as `hostName`. This is
measured first because it is the only candidate that adds no new concept.

Falsifier: a module reading the entry recurses during evaluation.

## D4. Candidate 2 — a specialArg at the `extraModules` seam

`clan.nix` passes `aspects` as a list shared by every machine
(`roles.default.extraModules = aspects`). A per-machine list would need the machine's
identity at that point, which `inventory.machines` has. If clan exposes `extraModules` per
machine — or if the import can be a function of `{ machineName }` supplied as a
specialArg — the collector reads an argument that is not part of the fixpoint, which is
exactly what a specialArg is for.

Falsifier: `_module.args`/`specialArgs` entries are only merged *into* the fixpoint, so a
read of them while definitions are being forced cycles (measured for `_module.args`).

## D5. Candidate 3 — one instance per machine variant

Correct and unattractive. `selectExports` already returns the matching set, so a variant can
be delivered by a second clan instance whose `extraModules` holds only the modules for
that variant. It works today, and it re-implements tags: the registry becomes an inventory
entry rather than a Nix attrset, and `clan.nix` enumerates variants.

It is the fallback only if D3 and D4 both fail, and it is what the current truth already
amounts to — hence the archive note that a second instance "remains the only working way to
scope an aspect".

## D6. If every candidate fails

Amend `openspec/specs/scope-resolution/spec.md` and `scoped-aspects/spec.md` to say aspects
are global-only, keep the resolver (it is correct and independently useful for `selectExports`
consumers), and strike the "every machine's variant" sentence from the record. A documented
limitation with a falsifier is a decision; an undocumented one is a bug.

## D7. What is not touched

- `lib/scope.nix`: resolution is correct. Its lazy refusal is a consequence of this cycle,
  documented and pinned by `test_a_wildcard_only_registry_answers_a_null_target`.
- The collector's delivery seam: `extraModules`, never a new one (ADR-0004).
- `mkForce`: never. Forcing a list discards other modules' contributions.

## Outcome, 2026-12-03: measured, and none of the three survives for per-machine aspects

| Candidate | Measurement | Result |
| --- | --- | --- |
| D3 inventory value | `options.clan` exposes `core`, `deployment`, `inventory`, `meta`, `networking` | `inventory` is a config option: reading it is the same cycle |
| D4 specialArg / per-machine `extraModules` | `_module.args` = `baseModules, diskoLib, extendModules, extraModules, imagePkgs, moduleType, modules, noUserModules, pkgs, utils`; no string equals `workstation` | no machine name is threaded; a sibling's `_module.args` cycles (measured earlier) |
| D5 variant instance | `selectExports (scope: …)` filters an already-built registry by parsed scope | works, and delivers variants rather than per-machine aspects |

Two facts from the same run decided the wording. `config.clan.core.settings.machine.name`
equals `"workstation"`, so the name *is* in config and simply cannot be read from a collector
whose definitions are forced first. And `modules/ci-runner.nix` reads
`config.networking.hostName` inside an option *default* without recursing, which pins the
cause: the cycle is producing a module's definitions, not reading a value.

**Decision taken, as pre-registered in D6.** Aspects are global-only; the registry refuses a
machine-scoped key by name; a machine variant is a second instance. The header comment that
claimed one instance "carries every machine's variant" is corrected, because it was never
true.
