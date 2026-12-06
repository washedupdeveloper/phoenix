# Architecture

Derived by `nix build .#architecture` from the **evaluated flake**, and asserted by
`checks.architecture`. Do not edit it: a map that is written by hand is true until the
next move.

```mermaid
graph LR
  self["self"]
  clan_core["clan-core"]
  base_system["base-system · base-system"]
  imports["importer · imports"]
  mycelium["mycelium · mycelium"]
  sshd_with_certs["sshd · sshd-with-certs"]
  user_nixolotl["users · user-nixolotl"]
  user_root["users · user-root"]
  wsl["wsl · wsl"]
  workstation[["workstation"]]
  nixolotl(["nixolotl"])
  self --> base_system
  clan_core --> imports
  clan_core --> mycelium
  clan_core --> sshd_with_certs
  clan_core --> user_nixolotl
  clan_core --> user_root
  self --> wsl
  base_system --> workstation
  imports --> workstation
  mycelium --> workstation
  sshd_with_certs --> workstation
  user_nixolotl --> workstation
  user_root --> workstation
  wsl --> workstation
  nixolotl --> workstation
```

## What it shows

- **inputs** — the flake inputs the services are actually built from (`self` for the
  ones this repository defines, `clan-core` for the ones clan ships).
- **services** — `clan.inventory.instances`, with the instance name under the module.
- **machines** — `nixosConfigurations`.
- **users** — `config.home-manager.users` on each machine.

An edge is a relation the evaluation decided: a service reaches the machines its role
tags select, and a user belongs to the machine that declares it.

## What it cannot show

Which *file* sets which option. Reading `options.*.definitionsWithLocations` forces
option defaults, and nixpkgs has defaults that throw on this platform — `boot.uki`
references `system.build.initialRamdisk`, absent on a WSL guest, and
`services.soundmodem` is a removed module. `builtins.tryEval` does not contain either
error: the whole evaluation aborts. The map therefore describes entities and their
connections, not modules.
