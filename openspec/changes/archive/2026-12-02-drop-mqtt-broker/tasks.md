# Tasks

Each task names the command that proves it. `nix flake check --keep-going` is the repo
gate and must stay green.

## 1. Remove the service

- [x] 1.1 The broker module, the microVM envelope, the isolation check and the proof
      script are gone from the tree.
      Prove: `git ls-files | grep -E 'mosquitto|microvms|service-isolation|proof-service'`
      prints nothing.
- [x] 1.2 The credential generator and its vars tree are gone.
      Prove: `test ! -e vars/per-machine/workstation/mosquitto-plant-monitor`.
- [x] 1.3 The machine no longer enables the service or opens its port.
      Prove: `services.mosquitto.enable` is `false`, `listeners` is `[]`, and
      `networking.firewall.allowedTCPPorts` is `[22,9651]`.
- [x] 1.4 The topology override is gone and the diagram still evaluates.
      Prove: the machine's `topology.nodes.workstation.services` has no `mosquitto` key.

## 2. Remove the evidence that described it

- [x] 2.1 The listener-render test and its helper are gone; the file still parses and the
      group builds.
      Prove: `nix-instantiate --parse tests/unit/default.nix`, then
      `nix build .#checks.x86_64-linux.system`.
- [x] 2.2 No file names the broker except this change's own record.
      Prove: `git grep -l -i mosquitto` lists only `openspec/changes/drop-mqtt-broker/…`.

## 3. Remove the surface it dragged in

- [x] 3.1 The `microvm` input and its two cache entries are gone.
      Prove: `nix flake lock` reports `Removed input 'microvm'` (and its two children), and
      `nix flake metadata --json | jq '.locks.nodes | has("microvm")'` is `false`.
- [x] 3.2 The unmerged change that described the envelope is gone.
      Prove: `test ! -e openspec/changes/host-services-in-microvms`.

## 4. Gate

- [x] 4.1 Everything green, including the three VM tests.
      Prove: `nix flake check --keep-going` → `GATE_EXIT=0`, `all checks passed!`
- [x] 4.2 Formatting and hooks clean.
      Prove: `nix fmt -- --ci`; `nix build .#checks.x86_64-linux.pre-commit`.

## Evidence

Measured on this machine, 2026-12-02.

| Claim | Command | Result |
| --- | --- | --- |
| the service is off | `nix eval --json .#nixosConfigurations.workstation.config.services.mosquitto.enable` | `false` |
| no listener remains | `nix eval --json …services.mosquitto.listeners` | `[]` |
| the port rule is gone | `nix eval --json …networking.firewall.allowedTCPPorts` | `[22,9651]` |
| the diagram has no broker | `nix eval --json …topology.nodes.workstation.services` | `harmonia`, `openssh`, … — no `mosquitto` |
| no module, check or script remains | `git ls-files \| grep -E 'mosquitto\|microvms\|service-isolation\|proof-service'` | no output |
| only the record names it | `git grep -l -i mosquitto` | 4 files, all under `openspec/changes/drop-mqtt-broker/` |
| the tree parses | `nix-instantiate --parse tests/unit/default.nix` | ok |
| the lock lost only the input | `git diff --stat flake.lock` | `38 deletions(-)`; `Removed input 'microvm'`, `'microvm/nixpkgs'`, `'microvm/spectrum'` |
| the lock is otherwise unchanged | `nix flake metadata --json \| jq '.locks.nodes \| has("microvm")'` | `false` |
| the aspect still reaches the machine | `nix eval …config --apply 'c: { nh = c.programs.nh.enable; gc = c.nix.gc.automatic; }'` | `{"gc":false,"nh":true}` |
| the gate | `nix flake check --keep-going` | `GATE_EXIT=0`, `all checks passed!` |
| the VM tier built, not skipped | `nix build .#checks.x86_64-linux.e2e-ports` | exit 0 |
| hooks | `nix build .#checks.x86_64-linux.pre-commit` | 12 hooks Passed, exit 0 |
| the check count did not drop | `nix eval …checks --apply 'cs: builtins.length (builtins.attrNames cs)'` | `30` before and after (one removed, `scope` added) |

## Out of scope

- The unmerged `feat/host-services-in-microvms` branch itself. Its commits are the record of
  the envelope; deleting a branch is the owner's call.
