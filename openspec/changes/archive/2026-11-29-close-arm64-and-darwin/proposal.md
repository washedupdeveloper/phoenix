# Close arm64 and darwin

## Why

This flake declares two systems and carries a Raspberry Pi template, a
`nixos-raspberrypi` input and an `aarch64-linux` binfmt registration on `workstation`
— for one machine that exists (`workstation`, `x86_64-linux`). Darwin was closed
earlier in the council repository; phoenix never had it, but the arm64 half is still
paid for on every evaluation and every lock refresh.

Nothing aims at `aarch64-linux`:

- `machines/` contains `workstation` only.
- `templates/machine/raspberry-pi-4/platform.nix` is the sole thing that keeps
  `aarch64-linux` in `systems`, and `test_the_declared_systems_are_the_systems_the_machines_run_on`
  derives the list from machines **and templates**, so the two are a matched pair.
- No CI run builds the arm leg; `gate.yml` explains at length why it is off.

The cost is not the build time — it is the surface: a flake input in the lock, a
template to keep working, a binfmt registration on the workstation, and prose in four
documents that describes a fleet this repository no longer targets. Closing it removes
all of that; re-opening it is a documented restore, not a rediscovery.

## What changes

- `systems = [ "x86_64-linux" ]`.
- The `nixos-raspberrypi` input, its `specialArgs` wiring and its lock entry go.
- `templates/machine/raspberry-pi-4/` and its `clan.nix` registration go.
- `boot.binfmt.emulatedSystems` stops registering `aarch64-linux` on `workstation`.
- The docs stop describing a two-platform fleet, and one place states how to
  re-enable a platform.

## Re-enabling

A platform returns by restoring what this change removes, in this order: the template
(or a machine) that aims at it, the line in `systems`, and any input that template
imports. `docs/platform-scope.md` records the exact list, and git holds the removed
files. Nothing here is a one-way door — but nothing here is maintained until then.

## Non-goals

- Removing the `x86_64-linux` CI matrix, which already exists so a second system is a
  matrix entry rather than a rewrite.
- Touching the council's own `--no-sandbox` platform handling, which lives in another
  repository.
