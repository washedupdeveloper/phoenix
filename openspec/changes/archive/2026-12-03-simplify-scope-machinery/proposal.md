# Proposal: delete the scope machinery, and carry every module through one seam

## Why

Two recent changes added a resolver and an aspect registry whose only production effect
is to apply **one** module to every machine. Measured on the tree: `scope.resolve` has one
call site, the registry holds one key (`":::"`), so ranking, ambiguity and specificity never
execute in any machine evaluation. The delivery also needs a fourth clan `importer`
instance — and there are already three of them, identical in shape and differing only in
their module list.

A registry, a resolver, a collector, a tripwire, two specs and an ADR currently stand
between the repository and `nix.gc.automatic = false`.

## What Changes

- Delete `lib/scope.nix` (179 lines), `modules/aspects.nix` (68 lines), the `scope` and
  `aspects` unit groups, and the two checks they generate.
- Fold the housekeeping settings (`nix.gc`, `programs.nix-ld`, `programs.nh`) into
  `modules/clanServices/base-system/default.nix`, which already reaches every machine by
  its own description ("Baseline NixOS settings shared by every machine in the clan"). It
  needs the flake path, so `clan.specialArgs` gains `flakePath = self.outPath` — the seam
  `base-system` already reads (`username ? null`).
- **BREAKING (internal):** merge the `home-manager`, `aspects` and `topology` importer
  instances into one `imports` instance whose `extraModules` lists all three module sets.
  Their names disappear from `clan show`; no machine's configuration changes.
- Delete `docs/scope-evidence.md`. What survives lives in the archived change records and
  in ADR-0005, which becomes the record of a rejection rather than of a design.
- Remove the five requirements that describe the deleted machinery.

## Capabilities

- **Modified Capabilities:** `scope-resolution` (four requirements removed),
  `scoped-aspects` (its only requirement removed).

## Impact

- Code: `lib/`, `modules/aspects.nix`, `modules/clanServices/base-system/default.nix`,
  `clan.nix`, `flake.nix`, `tests/unit/default.nix`, `AGENTS.md` (the layout table).
- Checks: 31 → 29; `scope` and `aspects` disappear with their groups.
- Machines: none. The same module set reaches each one, through fewer pieces.
