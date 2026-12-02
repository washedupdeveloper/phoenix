# Tasks

Each task names the command that proves it. Ticked means code **and** test landed; the open
ones are open, not "in progress".

## 1. The input

- [x] 1.1 `flake.nix` declares `microvm` following this flake's `nixpkgs`, with
      `microvm.cachix.org` in `nixConfig` only -- never in a machine's `substituters`.
      Prove: `nix eval --json '.#nixosConfigurations.workstation.config.nix.settings.substituters'`
- [x] 1.2 The lock records the input.
      Prove: `nix flake metadata --json | jq '.locks.nodes.microvm.locked'`

## 2. The two modules

- [x] 2.1 `modules/mosquitto-broker.nix` is the service with no virtualisation in it, and
      the machine imports it -- so the broker's listener, account, ACL and hash path are
      unchanged and now live in one place.
      Prove: `nix eval --json '.#nixosConfigurations.workstation.config.services.mosquitto.listeners'`
- [x] 2.2 `modules/microvms/broker.nix` is the envelope: `microvm.mem`/`vcpu`, one volume
      at the data directory, one user-mode interface, one forward, one credential share.
      Prove: `nix eval --raw '.#checks.x86_64-linux.service-isolation.drvPath'`
- [x] 2.3 The guest builds against the locked nixpkgs.
      Prove: `nix build --no-link --impure --expr '…declaredRunner'` (the proof script does it)
- [x] 2.4 A fresh volume is root-owned, so the envelope takes ownership before the broker
      starts, ordered on the mount.
      Prove: the guest's journal -- `Starting Give the broker's state volume to its user` then
      `Finished`, with the earlier `touch: … Permission denied` gone.

## 3. The host wiring (open)

- [ ] 3.1 `machines/workstation` imports `microvm.nixosModules.host`.
      **Open on purpose.** The guest does not serve (5.1), so wiring it would take the broker
      off the host on the next `nh os switch` and leave `tcp/1883` answering nothing.
- [ ] 3.2 The guest is declared in `microvm.vms`, so it starts with the host.
      Blocked by 5.1.

## 4. The proof

- [x] 4.1 `checks.service-isolation` asserts the envelope's declared shape, evaluated from
      the module rather than from the machine.
      Prove: `nix build --no-link -L '.#checks.x86_64-linux.service-isolation'`
- [x] 4.2 The check is inside the gate.
      Prove: `nix flake check --keep-going`
- [x] 4.3 The check and the guest boot one module: the machine imports
      `modules/mosquitto-broker.nix` and the envelope imports the same file.
      Prove: both `import` lines name the same path; removing one fails evaluation.
- [ ] 4.4 Each declared assertion is shown able to fail.
      Not done: the check's assertions have only ever passed.
- [x] 4.5 The runtime proof exists as a script, with the reason the gate does not carry it.
      Prove: `sudo scripts/proof-service-vm.sh` -- it runs; see 5.1 for why it exits non-zero.

## 5. The service (blocked)

- [ ] 5.1 The broker runs in the guest and answers on the declared port.
      **Fails.** Measured: the guest boots, mounts both shares and reaches a login prompt;
      `mosquitto.service` does not start. The first cause was found and fixed (volume
      ownership, 2.4); the remaining one is unidentified --
      `sudo scripts/proof-service-vm.sh` stops at `the broker never answered`.
- [ ] 5.2 The host's listener set is unchanged by the move.
      Blocked by 5.1.

## 6. Docs

- [x] 6.1 `docs/services.md` states where the broker runs, what the guest is, what is
      measured and what fails.
      Prove: the file's "Where the broker runs today" and the state table.
- [x] 6.2 `docs/testing.md` says where the broker went.
      Prove: the sentence in the Scope section.

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| the input locks | `nix flake lock` | `microvm` at `b3d2fae` |
| the machine's substituters did not move | `nix eval --json …substituters` | the three documented hosts + `cache.nixos.org` |
| the flake group still holds | `nix build --no-link '.#checks.x86_64-linux.flake'` | exit 0 |
| the host still runs the broker | `nix eval --json …services.mosquitto.enable` | `true`, listener 1883 |
| the machine builds | `nix build --no-link …system.build.toplevel` | exit 0 |
| the guest builds | proof script | builds against `26.11pre1082290.b6c8664` |
| the guest boots and mounts its shares | proof script, guest console | `Mounted /run/secrets/mosquitto`, `Mounted /var/lib/mosquitto`, login prompt |
| the volume ownership fix works | guest journal | `Finished Give the broker's state volume to its user`; no permission error |
| the broker starts in the guest | proof script | **fails** |
| the declared shape | `nix build --no-link -L '.#checks.x86_64-linux.service-isolation'` | exit 0, 3 s |
| the gate | `nix flake check --keep-going` | exit 0 |
| nested boot is not a gate | `runNixOSTest` attempt | `Timed out waiting for device /dev/disk/by-label/nix-store`; ~10× slow |

## Known gaps

- **The broker does not serve in the guest** (5.1). Everything up to `mount` is proven; the
  service start is not, and the machine is deliberately left alone until it is.
- **The nested gate was abandoned on measurement**, not convenience: three virtualisation
  layers, no store disk, ten times slower than wall clock.
- **`microvm.credentialFiles` cannot read a root-only file** because `microvm@` runs as user
  `microvm`; the credential is a root-served virtiofs share instead.
- **LAN reachability is unproven by construction**: the proof script talks to `127.0.0.1`,
  not through WSL's mirrored `eth0`.
