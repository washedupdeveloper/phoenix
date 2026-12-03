# ADR-0005: Scoped aspects wait for a machine name Clan can prove

**Status:** Accepted · 2026-12-03 · nixolotl

**Decision.**

1. `modules/aspects.nix` keeps a single global registry (`":::"`). No machine-scoped
   entry is added until the seam below changes.
2. `lib/scope.nix` refuses a `null` target axis only when that axis is read. The
   behaviour is documented, pinned by a test, and stated in the spec — not presented as
   an unconditional guarantee.
3. The per-machine path re-opens when Clan exposes the machine name where a module can
   read it without touching `config`: a module argument, or an inventory value that does
   not require the module fixpoint.

**Why.** Measured, not reasoned. Adding `":::workstation"` beside the global entry makes
`nixosConfigurations.workstation` fail with `error: infinite recursion encountered`. The
trace names the cycle:

```text
config.programs.nh.enable
  -> _module.freeformType                     (the submodule type-check)
  -> modules/aspects.nix:51                   (the collector's guard)
  -> config.networking.hostName               (the target's machine axis)
```

The submodule type-check forces the collector's definitions while `config` is still being
assembled. Any read of `config` in that position therefore recurses.

**Both shapes were tried, and both recurse.** Selecting the entry in the module body and
returning `lib.mkMerge (map …)` makes every definition depend on `config`; guarding each
entry with `lib.mkIf (scope.candidates …)` moves the read but not its position, and the
type-check still forces it. `evalModules` in isolation accepts `mkIf` on
`config.networking.hostName` and returns the guarded value, so the mechanism is sound in
general — the collision is with this graph, not with `mkIf`.

The same measurement explains the resolver's lazy refusal: forcing the target eagerly
(`lib.deepSeq`) fixes the `null` case and recurses on the real machine, for the identical
reason.

**Consequences.**

- Nothing is wrong in the shipped configuration: the registry holds only `":::"`, so the
  machine axis is never read and the collector never touches `config`.
- The claim in `2026-12-02-add-scope-resolution` that one instance "carries every
  machine's variant" is **unimplemented**. A second instance per machine variant remains
  the only working way to scope an aspect, which is what `selectExports` already gives.
- `lib/scope.nix` keeps its eager-refusing error for the case it can see, and a test
  records the case it cannot. A resolver that cannot read an axis cannot judge it.

## Addendum, 2026-12-03: the three candidate seams, measured

The decision above was taken on two shapes. Both remaining candidates were then tested
rather than argued, and each is closed by a measurement:

| Candidate | Measurement | Result |
| --- | --- | --- |
| A `specialArgs` entry carrying the machine name | `_module.args` on `workstation` contains `baseModules`, `diskoLib`, `extendModules`, `extraModules`, `imagePkgs`, `moduleType`, `modules`, `noUserModules`, `pkgs`, `utils` — and no string equal to the machine name | clan provides no machine-name specialArg, and a module argument set by a sibling is inside the same fixpoint (already measured) |
| An inventory value read without `config` | `options.clan` exposes `core`, `deployment`, `inventory`, `meta`, `networking` — `inventory` is a *config option*, so reading it is the cycle | closed |
| One variant instance via `selectExports` | `selectExports (scope: …)` filters by scope and returns the matching set; it is a pure function over an already-built registry and needs no machine identity inside the module system | **works** — a second clan instance per machine variant, which re-implements tags and is the fallback the archived change named |

Two facts from the same run shape the decision. `config.clan.core.settings.machine.name`
*does* equal `"workstation"`, so a machine name is present in config — it is simply
unreadable from a collector whose definitions are forced first. And `modules/ci-runner.nix`
reads `config.networking.hostName` in an option *default*, which is legal because a default
is evaluated on demand; the cycle is specific to producing a module's definitions.

**Consequence for the code.** `modules/aspects.nix` now refuses a machine-scoped key with
`lib.throwIf` and a message naming the key, so the limitation is enforced rather than
described, and `checks.x86_64-linux.aspects` proves the refusal. The header comment no longer
claims the registry carries every machine's variant.

**What would re-open this.** A `specialArgs` entry, or a module argument, supplied outside the
module list by the code that builds `nixosConfigurations` — clan-core's seam, not this
repository's. Until then the honest statement is: aspects are global, and a machine variant
is a second instance.
