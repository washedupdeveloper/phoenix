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
