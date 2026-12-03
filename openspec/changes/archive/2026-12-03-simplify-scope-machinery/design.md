# Design

## D1. Delete the resolver; do not keep it as insurance

Measured before the decision: `scope.resolve` has **one** call site (`modules/aspects.nix`),
and the registry it is called with holds **one** key (`":::"`). So `candidates` returns one
entry, `maximal` returns it, and `dominates` never runs. That is 179 lines and nine tests
whose production effect is "there is one entry, use it".

**Rejected: keep it for a future exports consumer.** No consumer is claimed (design D8 of
`2026-12-02-add-scope-resolution`), and the carrying cost is paid every time someone reads
`lib/`, writes a test, or wonders what resolves a scope. If an exports consumer appears, the
code is `git show 885e135:lib/scope.nix` and ADR-0005 explains the ranking. Deleted code is
recoverable; unused code is a tax with no expiry.

**Falsifier**: any caller of `scope.*` outside the deleted collector. `grep -rn 'scope\.\(resolve\|candidates\|maximal\|matches\)'` finds none.

## D2. One importer instance, not three

`clan.nix` declared `home-manager`, `aspects` and `topology` — all `module.name =
"importer"`, all `tags.all`, differing only in `extraModules`. One mechanism, three moving
pieces. They become one instance named `imports` with the union of the lists.

**Cost, stated**: the old names appear in `clan show` and in deploy output. An importer holds
no vars and no state, so the names were never load-bearing — and the machine's toplevel
derivation is byte-identical before and after, which is the proof that this is a rename of
nothing rather than a behavioural change.

**Falsifier**: `config.system.build.toplevel.drvPath` changes.

## D3. Housekeeping is baseline, so it lives in base-system

`base-system` describes itself as "Baseline NixOS settings shared by every machine in the
clan". Its `perInstance.nixosModule` is where fleet-wide settings already go, and it already
receives `username` from `specialArgs`. The housekeeping block (`nix.gc`, `programs.nix-ld`,
`programs.nh`) is exactly that kind of setting, so a separate `modules/housekeeping.nix`
would be a second home for the same concept.

`programs.nh.flake` needs the flake path. It arrives as `flakePath = self.outPath` in
`clan.specialArgs` — one value, greppable, and not a machine path (the repository may not
hardcode one).

**Falsifier**: `programs.nh.flake` is not the flake's store path, or the toplevel changes.

XX a `node1` from the service module set *without* the flake's `specialArgs`, so a required
`flakePath` breaks them with `attribute 'flakePath' missing`. It defaults to `null`, which
`programs.nh.flake` accepts; the unit suite asserts the real machines get a store path, so a
machine that lost the argument fails the gate rather than silently switching from `cwd`.

## D4. ADR-0005 survives the code

It is the only record of a trap that cost two implementation attempts and two review rounds:
a module cannot choose its definitions from a value that only exists once definitions are
collected. That lesson is independent of the resolver. The ADR is rewritten to state the
rejection — the scope registry is not worth building — and keeps the trace, the three shapes
that cycled, and the four seam measurements.

## D5. What is not touched

OpenSpec itself, clan-core, the broker removal, the `vm-sandbox` change, and every machine's
`configuration.nix`. This change removes machinery; it re-designs nothing that works.

## D6. `flakePath` is required, and every evaluation path supplies it

A pattern default does not work here: nixpkgs synthesises a module argument from
`_module.args` for every name in the function's formals, so `flakePath ? null` is never
reached — the key exists as a thunk and throws `attribute 'flakePath' missing` when forced.
Measured, after a `? null` default failed exactly this way.

So the argument is required and each path states it: the real machines take it from
`clan.specialArgs`, and clan's e2e harness — which builds `node1` from the service module
set alone — declares `_module.args.flakePath = null` beside the `username` it already
declares. A test VM switches nothing, so null is the honest value there.

**Falsifier**: a path that forgets it fails at evaluation with the attribute name, which is
the loud failure a required argument buys.
