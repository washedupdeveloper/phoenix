# Platform scope

This flake declares **one** system: `x86_64-linux`. Everything else is closed — not
broken, not half-supported, closed. This page says what closing a platform removed, and
the three edits that bring one back.

## Why one

`systems` is a build contract, not a wish list: a system listed there is a promise that
every `perSystem` output evaluates for it, and
`test_the_declared_systems_are_the_systems_the_machines_run_on` fails a declared system
that no machine **or template** aims at. One machine exists (`workstation`,
`x86_64-linux`), so one platform is aimed at.

## What a close removes

Closing a platform is not one line. `aarch64-linux` was closed on 2026-11-29 and took
all of this with it:

| Removed | Why it was part of the cost |
| --- | --- |
| the line in `systems` | the declaration itself |
| `templates/machine/raspberry-pi-4/` | the only thing that *aimed* at arm64; the systems check derives its expectation from templates |
| its `clan.nix` registration | a template that resolves to a deleted directory fails at `clan machines create` |
| the `nixos-raspberrypi` input, its `specialArgs` wiring and its lock entry | a flake input nothing imports is a lock refresh and a store path nobody uses |
| `boot.binfmt.emulatedSystems` on `workstation` | registered qemu-user so the gate could build the arm leg; with no arm leg it is an unused kernel capability |
| prose in `testing.md`, `flake-internals.md`, `adding-a-machine.md`, `milestone.md`, `recommendations.md`, `gate.yml` and three code comments | each described a two-platform fleet |

Darwin needs no entry here: the review-council repository removed its Darwin systems in
`2026-11-22-close-review-breakpoints`, and phoenix never declared one. Nothing in either
repository now advertises macOS.

## How to bring a platform back

Three edits, in this order. Git holds every removed file — `git log --diff-filter=D --
templates/machine/raspberry-pi-4` finds the commit, and that diff is the recipe.

1. **Restore or add the thing that aims at it.** Either `git revert` the template, or add
   a machine under `machines/<name>/` with `nixpkgs.hostPlatform` set to the platform.
   Without this the next step fails the systems check by design.
2. **Declare the platform** in `systems` in `flake.nix`.
3. **Restore anything the template imports** — for the Pi that was the
   `nixos-raspberrypi` input and its `clan.specialArgs` wiring. Then `nix flake lock`.

If the platform cannot be built natively, add a builder:
`boot.binfmt.emulatedSystems = [ "<system>" ]` on the host that runs the gate, which is
what the Pi needed. The VM tier (`modules/flake/tests.nix`) gates `e2e-*` behind
`isx86_64`; a foreign platform needs that gate re-examined rather than just removed,
because `runNixOSTest` boots a guest of the system under test and nested emulation
proves nothing.

## What not to do

- **Do not add a system on the chance it will be used.** It costs an evaluation path, a
  lock entry and a CI leg, and the check above fails it: a declared system nothing aims
  at is surface nothing exercises.
- **Do not disable the systems check to allow it.** The check is what keeps `systems`
  honest; a platform with no machine behind it is exactly what it exists to catch.
- **Do not collapse the CI matrix.** It is a matrix of one on purpose: a second platform
  is an entry, not a rewrite.
