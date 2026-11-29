# Design

## D1. The template is the platform

`test_the_declared_systems_are_the_systems_the_machines_run_on` computes the expected
set from machines **plus templates**, deliberately: a template that no machine has been
created from yet still counts as the repository aiming at that platform. That makes
`templates/machine/raspberry-pi-4/platform.nix` the only reason `aarch64-linux` is
declared, and deleting one without the other fails the check. They move together, which
is the guard working as intended rather than an obstacle.

## D2. Close the whole cost, not the visible half

Removing `aarch64-linux` from `systems` alone would leave: a lock entry for
`nixos-raspberrypi`, a `specialArgs` wiring that hands the template a module set nothing
imports, a qemu-user binfmt registration on `workstation`, a clan template that fails to
apply, and four documents describing a two-platform fleet. Each is a thing the next
reader has to check and dismiss. The requirement is that closing a platform removes its
cost, so all of it goes.

The binfmt entry is the one with a live effect: `boot.binfmt.emulatedSystems` makes the
kernel able to exec aarch64 binaries, and it exists so the arm leg can be built under
emulation. With no arm leg it is an unused capability registered at boot.

## D3. Re-enabling is a documented restore, not a rewrite

Git holds every removed file, so the procedure is: restore the template (or add a
machine), add the platform to `systems`, and restore any input that template imports.
`docs/platform-scope.md` states that in three lines and points at `git log` for the
removed tree — including the exact commit that removed it, so the diff that closes a
platform is also the recipe for opening it.

## D4. What is explicitly not removed

The CI gate stays a matrix of one. `gate.yml` already says a second system is one matrix
entry; collapsing the matrix would make re-adding a platform a rewrite instead of an
edit, which is the thing the "re-enableable" requirement is about.

## D5. Cost

This change should *reduce* source size, not grow it: no `src` here, but the flake loses
an input and a template, and `docs/testing.md` loses a two-platform section. The only
additions are `docs/platform-scope.md` and the change's own artifacts.
