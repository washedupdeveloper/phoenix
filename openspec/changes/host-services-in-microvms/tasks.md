# Tasks

Each task names the command that proves it. **None is ticked**: this change is a plan, and
a tick means code and test have landed. The measurements that justify the plan are in
`design.md` and repeated under Evidence so they are not mistaken for results.

## 1. The input

- [ ] 1.1 `flake.nix` declares `microvm` following this flake's `nixpkgs`, and
      `microvm.cachix.org` in `nixConfig` only — never in a machine's `substituters`.
      Prove: `nix eval --json '.#nixosConfigurations.workstation.config.nix.settings.substituters'`
      still returns the three documented hosts, and `nix build .#checks.x86_64-linux.flake`.
- [ ] 1.2 The lock records the input, so the pin is reviewable.
      Prove: `nix flake metadata --json | jq '.locks.nodes.microvm.locked'`.

## 2. The guest

- [ ] 2.1 A guest module for the broker: `microvm.mem`, `microvm.vcpu`, one volume for its
      state, one tap interface, and the broker's own declarative config. No
      `virtualisation.*` option (design D5).
      Prove: `nix eval --raw '.#nixosConfigurations.workstation.config.microvm.vms.broker.config.config.microvm.declaredRunner.drvPath'`
- [ ] 2.2 The guest builds against the locked nixpkgs.
      Prove: `nix build --no-link '.#nixosConfigurations.workstation.config.microvm.vms.broker.config.config.microvm.declaredRunner'`

## 3. The host

- [ ] 3.1 `machines/workstation` imports `microvm.nixosModules.host`.
      Prove: `nix eval --json '.#nixosConfigurations.workstation.config.systemd.services' --apply 's: builtins.filter (n: builtins.match "microvm.*" n != null) (builtins.attrNames s)'`
      lists `microvm@` and its companions.
- [ ] 3.2 The guest is declared in `microvm.vms`, so it starts with the host.
      Prove: `nix eval --json '.#nixosConfigurations.workstation.config.microvm.autostart'`
      names the guest, and `systemctl is-enabled microvm@broker.service` on the machine.

## 4. The proof

- [ ] 4.1 A check boots the guest and asserts every scenario in
      `specs/service-isolation/spec.md`.
      Prove: `nix build .#checks.x86_64-linux.service-isolation`
- [ ] 4.2 The check is inside the gate, not beside it.
      Prove: `nix eval --json '.#checks.x86_64-linux' --apply builtins.attrNames` contains
      it, then `nix flake check --keep-going`.
- [ ] 4.3 The check and the host boot one module, not two copies.
      Prove: both the `microvm.vms` entry and the check import the same path; removing the
      import makes evaluation fail rather than silently booting a different guest.
- [ ] 4.4 Each new assertion is shown able to fail — break the property, watch the named
      scenario report, restore it.
      Prove: the check's log for the broken run, kept in the commit body.

## 5. The service

- [ ] 5.1 The broker runs in the guest, with its data in the declared volume.
      Prove: the declared port answers from the host; a message published and read back
      across a guest restart survives.
- [ ] 5.2 The host's listener set is unchanged by the move.
      Prove: `nix build --rebuild .#checks.x86_64-linux.e2e-ports` still reports only the
      declared set.

## 6. The operator

- [ ] 6.1 `docs/services.md`: how to start and stop a guest, where its state lives, and how
      to remove one (`systemctl stop microvm@<name>` then remove `/var/lib/microvms/<name>`).
      Prove: the file names both the unit and the state path, and `nix fmt -- --ci` is clean.
- [ ] 6.2 `docs/testing.md` gains one line saying where a service runs, pointing here and at
      `openspec/specs/service-isolation/spec.md`.
      Prove: the line exists; the markdown gate passes.

## Evidence

Taken while writing this change. **None of these ticks a task** — they establish that the
plan is buildable, not that it is built.

| Claim | Command | Result |
| --- | --- | --- |
| microvm.nix composes with this flake's pin | build a guest whose `nixpkgs` is `nixpkgs-26.11pre1082290.b6c8664` | builds, 52 s |
| the host module evaluates without clan | `nix eval … .config.microvm.autostart` on a plain `nixosSystem` | `[]` |
| the host module's units | `nix eval --json … .config.systemd.services --apply 'attrNames'` | `microvm-{tap,macvtap,pci,virtiofsd,set-booted}@`, `microvm@` |
| boot to a service | cloud-hypervisor guest, prepopulated store | 6.70 s |
| boot, qemu, prepopulated store | same guest, qemu | 8.2 s |
| boot with the host store over 9p | same guest, `microvm.shares` | 29.1 s |
| a user cannot run the virtiofs share | `bin/virtiofsd-run` | `Can't drop privilege as nonroot user` |
| cloud-hypervisor has no user networking | `microvm.interfaces` with `type = "user"` | assertion failure |
| the sandbox guest does not port to this harness | import `modules/flake/sandbox-guest.nix` | `virtualisation.cores` does not exist |
| tap is possible on this guest | `ls /dev/net/tun`; `grep tun /proc/modules` | present; loaded |
| the incumbent test tier, for scale | `nix build --rebuild .#checks.x86_64-linux.e2e-ports` | exit 0, boot 11.38 s, script 14.33 s |
| nix-vm-test has no NixOS target | `nix eval --json 'github:numtide/nix-vm-test#lib.x86_64-linux' --apply builtins.attrNames` | `archlinux debian fedora rocky ubuntu` |

## Known gaps

- **The check needs `/dev/kvm`.** Like every `e2e-*`, it is gated behind
  `pkgs.stdenv.hostPlatform.isx86_64`, so a builder without KVM cannot run it; the gate
  would report it as a missing system feature, not a failure.
- **A restart is not instant.** 6.7 s to a running service is the honest floor for this
  shape; a service that must not drop traffic needs two guests behind a forward, which is
  not in this change.
- **`/var/lib/microvms` is root-owned state with an owner.** Nothing collects it. Deleting
  a VM is an operator step, documented in 6.1, and a forgotten directory is a directory
  that stays.
- **Whether the guest's closure is retained against `nix store gc` is unverified.** The host
  module links the runner under the state directory; whether that link is a GC root is a
  claim this change does not make until it has been measured.

## Out of scope

- The Hermes backend's migration (design D7).
- Any test-tier change (design D2).
- A second machine, or `deploy.targetHost` for a remote guest.
- Removing the bubblewrap sandbox; it stays the right boundary for a command, not a service.
- `numtide/nix-vm-test`, which targets other distributions (design D2).
