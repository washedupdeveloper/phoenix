# Tasks

Each task names the command that proves it. Ticked means code **and** proof landed.

## 1. The input

- [x] 1.1 `flake.nix` declares `microvm` following this flake's `nixpkgs`, with
      `microvm.cachix.org` in `nixConfig` only -- never in a machine's `substituters`.
      Prove: `nix eval --json '.#nixosConfigurations.workstation.config.nix.settings.substituters'`
- [x] 1.2 The lock records the input.
      Prove: `nix flake metadata --json | jq '.locks.nodes.microvm.locked'`

## 2. The two modules

- [x] 2.1 `modules/mosquitto-broker.nix` is the service with no virtualisation in it, and the
      machine imports it -- same listener, account, ACL and hash path, one place.
      Prove: `nix eval --json '.#nixosConfigurations.workstation.config.services.mosquitto.listeners'`
- [x] 2.2 `modules/microvms/broker.nix` is the envelope: memory, vCPU, one volume at the data
      directory, one user-mode interface, one forward, one credential share.
      Prove: `nix build --no-link -L '.#checks.x86_64-linux.service-isolation'`
- [x] 2.3 The guest builds against the locked nixpkgs.
      Prove: `sudo scripts/proof-service-vm.sh` builds `microvm-qemu-broker`.
- [x] 2.4 A fresh volume is root-owned, so the envelope takes ownership before the broker
      starts, ordered on the mount.
      Prove: the guest journal shows `Finished Give the broker's state volume to its user`,
      and the earlier `touch: … Permission denied` is gone.
- [x] 2.5 The guest's own firewall admits the declared port. Without it qemu accepts the
      connection, the broker runs, and nothing answers.
      Prove: `sudo scripts/proof-service-vm.sh` -- the broker answers on the forward.

## 3. The host wiring (open)

- [ ] 3.1 `machines/workstation` imports `microvm.nixosModules.host`.
      **Open by decision.** The guest is proven through the CLI runner; the `microvm@`
      systemd path is not. Wiring it moves a service that is in use.
- [ ] 3.2 The guest is declared in `microvm.vms`.
      Blocked by 3.1.

## 4. The proof

- [x] 4.1 `checks.service-isolation` asserts the envelope's declared shape, evaluated from
      the module rather than from the machine.
      Prove: `nix build --no-link -L '.#checks.x86_64-linux.service-isolation'`
- [x] 4.2 The check is inside the gate.
      Prove: `nix flake check --keep-going`
- [x] 4.3 The check and the guest boot one module: the machine imports
      `modules/mosquitto-broker.nix`, and so does the envelope.
- [ ] 4.4 Each declared assertion is shown able to fail.
      Not done: the check's assertions have only ever passed.
- [x] 4.5 The runtime proof exists as a script, with the reason the gate does not carry it.
      Prove: `sudo scripts/proof-service-vm.sh` -- exit 0, six assertions.

## 5. The service

- [x] 5.1 The broker runs in the guest and answers on the declared port.
      Prove: `sudo scripts/proof-service-vm.sh` -- `PASS the broker answers on the guest's
      declared port`, `PASS a wrong password is refused`, `PASS the ACL denies a tree outside
      plants/#`, `PASS memory is 512M`, `PASS vCPUs is 1`, `PASS the port closes when the
      guest stops`.
- [ ] 5.2 The host's listener set is unchanged by the move.
      Blocked by 3.1: nothing has moved yet.

## 6. Docs

- [x] 6.1 `docs/services.md` states where the broker runs, what the guest is, the three
      gotchas and the retention caveat.
- [x] 6.2 `docs/testing.md` says where the broker went.

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| the input locks | `nix flake lock` | `microvm` at `b3d2fae` |
| the machine's substituters did not move | `nix eval --json …substituters` | the three documented hosts + `cache.nixos.org` |
| the host still runs the broker | `nix eval --json …services.mosquitto.enable` | `true`, listener 1883 |
| the machine builds | `nix build --no-link …system.build.toplevel` | exit 0 |
| the guest builds | proof script | against `26.11pre1082290.b6c8664` |
| the guest boots and mounts its shares | proof script, guest console | `Mounted /run/secrets/mosquitto`, `Mounted /var/lib/mosquitto` |
| the broker starts in the guest | guest journal | `Opening ipv4 listen socket on port 1883`, `Started Mosquitto MQTT Broker Daemon` |
| the broker serves | proof script | 6 assertions, exit 0 |
| the declared shape | `nix build --no-link -L '.#checks.x86_64-linux.service-isolation'` | exit 0 |
| the gate | `nix flake check --keep-going` | exit 0 |
| nested boot is not a gate | `runNixOSTest` attempt | `Timed out waiting for device /dev/disk/by-label/nix-store`; ~10x slow |

## Known gaps

- **The machine does not declare the guest** (3.1). Proven through the CLI runner only; the
  systemd `microvm@`/`microvm-virtiofsd@` path is unproven, and wiring it moves a live service.
- **Retained messages are not asserted to survive a stop.** mosquitto flushes on SIGTERM and
  a microVM stop kills qemu, so survival cannot be proven by this harness and may not hold.
- **The nested gate was abandoned on measurement**, not convenience: three virtualisation
  layers, no store disk, ten times slower than wall clock.
- **`microvm.credentialFiles` cannot read a root-only file** because `microvm@` runs as user
  `microvm`; the credential is a root-served virtiofs share instead.
- **LAN reachability is unproven by construction**: the proof talks to `127.0.0.1`, not
  through WSL's mirrored `eth0`.

## What cost the most, in order

1. The guest's firewall, silently swallowing the forward.
2. `hashedPasswordFile` wanting the hash alone rather than a `mosquitto_passwd` line.
3. The root-owned volume and the pre-start that writes into it.
4. `microvm@` running as `microvm`, which rules out `credentialFiles` for a root-only file.
