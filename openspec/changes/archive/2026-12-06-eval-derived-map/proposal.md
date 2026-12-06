# Proposal: the map is read from the evaluation, not from the tree

## Why

The map is supposed to say how the pieces fit together. Today it says how the *directory*
is shaped: `readDir machines`, `readDir modules/home`, `readDir modules/clanServices`, and
`import ../../clan.nix`. None of that is configuration. Renaming a directory changes the
picture; changing what a machine actually gets does not.

## What Changes

- Nodes come from the flake's evaluated outputs: `nixosConfigurations` (machines),
  `clan.inventory.instances` (services), each machine's `home-manager.users`, and
  `inputs` (what the flake is built from).
- Edges come from the inventory's tag membership: an instance reaches the machines whose
  tags its roles select.
- `readDir`, `../../clan.nix` and every other path into the repository leave the generator.
- The visual style does not change.

## Impact

- `modules/flake/architecture.nix`, `docs/architecture.md`, `docs/architecture.svg`.
- One new check, `checks.map-eval`.

## Out of scope, with the measurement

A per-file map ("which module sets which option") is not implementable on this platform.
`options.<ns>.definitionsWithLocations` forces option defaults, and nixpkgs has defaults
that throw: `boot.uki` references `system.build.initialRamdisk`, which does not exist on a
WSL guest (`attribute 'initialRamdisk' missing`), and `services.soundmodem` is a removed
option module that throws on touch. `builtins.tryEval` does not contain either error —
measured: the whole evaluation aborts. So the map describes entities and their connections,
not files.
