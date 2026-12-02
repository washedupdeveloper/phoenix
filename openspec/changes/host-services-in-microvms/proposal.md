# Host services in MicroVMs

## Why

`workstation` runs its long-lived services inside the host: the mosquitto broker and the
Hermes backend share its kernel, its nix daemon and its resource budget, so a broker that
leaks or a backend that forks takes the machine down with it. `docs/testing.md` records
that both are "enabled by hand here and expected to leave" — and nothing yet says where
they go. This change builds the destination.

## What Changes

- A service can be declared as a NixOS guest and run as a microVM through `microvm.nix`:
  its own kernel, its own nix daemon, memory and vCPUs fixed at boot, and only the state it
  declares shared in.
- The guest is an ordinary NixOS configuration in this flake, so the service's module, its
  package set and its declarative config are objects the repository already builds.
- `workstation` gains `microvm.nixosModules.host`, which contributes `microvm@`,
  `microvm-virtiofsd@` and `microvm-tap-interfaces@`, and the `/var/lib/microvms` state
  root.
- The broker moves first, as a guest with one volume and one declared port. The Hermes
  backend is the second consumer of the same three edits, not part of this change.
- The `e2e` tier and the bubblewrap sandbox are **unchanged**: `microvm.nix` is a runner,
  not a test harness (design D2).

## Capabilities

### New Capabilities

- `service-isolation`: a long-lived service runs in a guest of its own — bounded resources,
  declared state, declared network, and a refusal rather than a fallback to the host.

### Modified Capabilities

None.

## Impact

- `flake.nix`: one new input (`microvm`, following this flake's locked nixpkgs) and one
  `nixConfig` entry for its binary cache. The machine's own `substituters` do not move;
  `tests/unit/flake.nix` pins them to three hosts.
- `modules/clanServices/`: a guest module for the service.
- `machines/workstation`: imports the host module.
- New host state: `/var/lib/microvms/<name>`, root-owned and persistent. The operator's
  cleanup step is documented in `docs/services.md`, not automated.
- Unchanged: `modules/flake/tests.nix`, every `checks.e2e-*`, `bin/sandbox`, the
  `vm-sandbox` change.

## Not in this change

- `numtide/nix-vm-test`, rejected on verified evidence (design D2): it has no NixOS target.
- Replacing the `e2e` harness, rejected on measurement (design D2).
- The Hermes backend's migration, which needs a credential-delivery decision of its own
  (design D7).
