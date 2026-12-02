# Design

## Measured before any of it

Every number below was taken on this host (`x86_64-linux`, WSL2 NixOS, AMD-V, `/dev/kvm`)
while writing this change. None of it is quoted from a project's own README.

| Fact | Command | Result |
| --- | --- | --- |
| microvm.nix composes with **this** pin | `nix build` a guest whose `nixpkgs` is the locked channel tarball | builds, 52 s |
| the host module needs no clan | `nix eval … .config.microvm.autostart` | `[ ]`, and six units appear |
| boot to a running service | guest with `microvm.storeOnDisk`, cloud-hypervisor | 6.70 s (qemu: 8.2 s) |
| the same, store shared over 9p | `microvm.shares` + qemu | 29.1 s (4.4× slower) |
| virtiofs storage share as a user | `bin/virtiofsd-run` | **refused**: `Can't drop privilege as nonroot user` |
| cloud-hypervisor networking | `microvm.interfaces = [{ type = "user"; … }]` | **assertion failure**: unsupported, tap only |
| the sandbox guest under a second harness | import `modules/flake/sandbox-guest.nix` into a microvm guest | **evaluation error**: `virtualisation.cores` does not exist |
| tap is possible on this guest | `ls /dev/net/tun`, `grep tun /proc/modules` | present, module loaded |
| the incumbent test tier, for comparison | `nix build --rebuild .#checks.x86_64-linux.e2e-ports` | exit 0, boot 11.38 s, script 14.33 s |

## D1. microvm.nix runs a service; it does not test one

A service has a lifecycle a test does not: it starts with the host, restarts on failure,
keeps state between runs and answers a port for months. microvm.nix is built for exactly
that (`microvm.vms`, `microvm.autostart`, volumes, taps), and it composes with the pin this
flake locks.

Rejected:

- **`systemd-nspawn`.** A shared kernel, already rejected for the sandbox in
  `vm-sandbox/design.md` D2, and the reason is the same here.
- **A `runNixOSTest` guest as the deployment.** The driver is a test harness: it runs a
  Python script and returns a verdict, and it has no lifecycle to give a service. The
  isolation check stays a check.

## D2. The test tier is not changed, and this is the measurement that decides it

`microvm.nix` is a **runner**, not a test framework. Its own checks are
`nixos/tests/make-test-python.nix` — the same infrastructure `pkgs.testers.runNixOSTest`
wraps — so adopting it for `e2e-*` would move every test onto a harness with no
`testScript`, no `wait_for_unit`, no multi-node and no `subtest`, to save boot time on a
tier whose assertions take 14 s.

Two harder facts close it:

- **The sandbox guest cannot be shared between two harnesses.** Importing
  `modules/flake/sandbox-guest.nix` into a microvm guest fails evaluation:
  `The option 'virtualisation.cores' does not exist`. That option is the test driver's, so
  the module is coupled to the harness it was written for — and `vm-sandbox/design.md` D3
  exists so the check and the runner boot the *same* module.
- **The incumbent already does the thing microvm.nix would be adopted for.** `e2e-ports`
  boots in 11.38 s with a `virtiofsd` the driver starts and stops unprivileged.
  microvm.nix's equivalent share needs root (D3).

Rejected: **`numtide/nix-vm-test`.** Verified against its flake, not its README:
`lib.x86_64-linux` exposes exactly `archlinux debian fedora rocky ubuntu` — no NixOS
target. Every guest here is NixOS. It would be the right tool for testing a package on
another distribution, which this flake does not ship.

## D3. systemd-managed and root, not the CLI runner

The share that makes a guest cheap — the host's `/nix/store`, so a package is not baked
into an image — is `virtiofs`, and `virtiofsd-run` refuses to start as a non-root user.
`cloud-hypervisor` has no user-mode networking, so a networked guest needs a tap, which
also needs privilege. The ergonomic path is therefore `microvm@.service` under
`/var/lib/microvms`, which is root-owned system state.

That is acceptable for a service and **wrong for the ephemeral sandbox**, which is why D2
and `vm-sandbox` are untouched: a cleanup guarantee that depends on the operator removing
a root-owned directory is not the guarantee that change is about.

Consequence to state plainly: this capability adds host state with an owner. The cleanup
step is documented, not automated.

## D4. The cache goes in `nixConfig` only

`tests/unit/flake.nix` asserts the machine substitutes from exactly three hosts
(`nix-community`, `pre-commit-hooks`, `numtide`) and not from clan's. Adding microvm's
cache to `base-system` would fail that test, which is the test doing its job: accepting a
flake's config is a trust decision, and this repository keeps caches at system level while
declaring others only for third-party evaluators — the same treatment `cache.clan.lol`
already gets.

## D5. Resources come from `microvm.*`, never `virtualisation.*`

`virtualisation.memorySize`, `cores`, `diskSize` and `vlans` are the test driver's options.
A guest must set `microvm.mem` and `microvm.vcpu`, or it fails evaluation (measured above).
This is the concrete cost of D2's split: the two harnesses cannot share one guest module,
so a service guest and the sandbox guest are two files.

## D6. What this does not claim

- **Not a proof against a hypervisor escape.** It is a smaller attack surface than the
  host, not a guarantee about QEMU or KVM.
- **Not multi-host.** One machine exists (`workstation`); a second would need
  `deploy.targetHost` before any of this is useful remotely.
- **Not a replacement for `nix build`.** A derivation is still the strongest boundary for
  anything expressible as one.
- **Not a network policy.** The guest's exposure is whatever the declared tap and port
  forward say, and `e2e-ports` continues to be the check that notices an undeclared
  listener on the host.

## D7. Why the plan stops at one service

Moving the broker proves the shape end to end: a guest, a volume, a port, a check, a
cleanup note. Moving the Hermes backend in the same change would double the guest modules
before the first one is known to restart cleanly, and the backend carries credentials whose
delivery into a guest is its own decision. One service, then re-read the result.
