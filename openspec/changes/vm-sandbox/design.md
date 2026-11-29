# Design

## D1. A VM, not a stronger namespace

The bubblewrap sandbox's three holes are all consequences of sharing the host kernel and
daemon, so no flag closes them: masking the daemon socket would break `nix` for legitimate
work and would still leave a shared kernel and unbounded resources. A guest kernel is a
different class of boundary, and it is the only one this repository can test.

The bubblewrap path is **not** removed. It costs ~0 s, it is right for a command that
already has everything on `PATH`, and it is the only option on a host without KVM. The
VM is for untrusted work; the split is stated in `docs/sandbox.md`.

## D2. `runNixOSTest` is the runner, not `build-vm`

`nixos-rebuild build-vm` boots a guest and leaves you at a console; there is no supported
way to run a command and collect its exit status and output. `runNixOSTest` is the
*test driver*, and it exists precisely to boot a guest, run a script and report a result.

Reusing it means the sandbox and its proof are the same mechanism:

- the runnable sandbox is a test whose script is the caller's command;
- the isolation check is a test whose script asserts the constraints.

Rejected:

- **`build-vm` plus an SSH backdoor** (the wiki's `interactive.sshBackdoor`). Two moving
  parts, a port or vsock to manage, and a key to distribute, for no extra guarantee.
- **`numtide/nix-vm-test` as the harness.** Verified against its flake, not its README:
  `lib.x86_64-linux` exposes exactly `archlinux debian fedora rocky ubuntu` — **no
  `nixos` target**. It exists to boot *other* distributions; a NixOS guest is out of
  scope for it. But its own README states it "builds on the NixOS VM test
  infrastructure", which is `runNixOSTest` — so following numtide for a NixOS guest is
  using that infrastructure, with their conventions adopted below.
- **`systemd-nspawn`.** Still a shared kernel.

### D2b. Numtide's conventions, adopted

The tool cannot boot our guest, but the approach is sound and is what this change
follows:

| Convention | How it appears here |
| --- | --- |
| one command runs everything (`nix build .`) | `nix build .#checks.…sandbox-vm-isolation` |
| `sharedDirs` — sharing is explicit and named | no host path is shared; `mkSandboxGuest` takes an optional, named share list instead of inheriting one |
| Python `testScript` | the checker is a `runNixOSTest` script, in Python |
| a fresh VM per run, "no fear of breaking something" | one guest per invocation, disposed after |
| `.sandboxed` — the build does not touch the host | the guest image is a Nix derivation, built in the build sandbox |

If a non-NixOS guest is ever wanted — testing on Debian, say — `nix-vm-test` is the
right tool for exactly that, and it would be a second capability rather than a
replacement.

## D3. One module, two consumers

`mkSandboxGuest` returns the NixOS module for the guest. The `sandbox-vm` app and the
`sandbox-vm-isolation` check both import it. A test that booted a *different*
configuration would prove nothing about what a user runs, which is the failure this
structure exists to prevent.

## D4. Sources

| Source | Use |
| --- | --- |
| NixOS manual `#sec-nixos-tests`, and `pkgs.testers.runNixOSTest` as shipped in the pinned nixpkgs (`doc/build-helpers/testers.chapter.md:662`) | **authoritative**, read from the store rather than the web |
| this repository's `tests/e2e/*` and `modules/flake/tests.nix` | ground truth for this host: they already build `vm-test-run-*` |
| NixOS wiki `NixOS_VM_tests` | self-declared outdated; only its debugging tips, and only after reproducing them |
| NixOS wiki `NixOps/Virtualization` | about NixOps, which is archived; concept only, rejected |
| `nh2/nixos-vm-examples` | last commit 2021; predates `runNixOSTest`; rejected |
| numtide `nix-vm-test` | flake inspected: targets `archlinux debian fedora rocky ubuntu`, no NixOS. Its README says it builds on the NixOS VM test infrastructure, so that infrastructure is what a NixOS guest uses. Approach adopted (D2b), package not |

Decisive local evidence before any of it: `/dev/kvm` exists with `svm`, and both existing
e2e checks build, so the harness is known-good on this machine.

## D5. What the VM already gives, and what it does not

Measured in a prototype guest on this host:

| Constraint | Result |
| --- | --- |
| virtualisation | `kvm` |
| boot to `multi-user.target` | 18.4 s |
| default route | none |
| `1.1.1.1:443` | blocked |
| DNS | none |
| `/mnt`, `/home/<user>` | absent |
| `/nix/store` writable | no (`overlay ro`, virtiofs lowerdir) |
| memory / CPUs | 986 MB / 1, from the module |
| host shares | `/nix/.ro-store` (ro), `/tmp/shared` and `/tmp/xchg` (**rw**, build-tmp backed) |
| leftover interface | `eth0`, `operstate=down`, no address, no route |

The last two rows are why the spec has scenarios instead of assumptions: the driver
shares `/tmp/shared` and `/tmp/xchg` for file transfer, and `vlans = []` does not remove
`eth0`. Both must be **asserted inert**, not assumed.

## D6. Cost, and why it is acceptable

18.4 s to boot plus the evaluation of the test derivation. A command-per-boot is the
honest model: it is what makes "nothing survives" true rather than aspirational. The
bubblewrap path remains for the fast case.

## D7. What this does not claim

- Not a defence against a kernel or QEMU escape.
- Not a side-channel boundary.
- Not a network policy: the guest has no route at all, so there is nothing to allow.
- Not a replacement for `nix build`.
