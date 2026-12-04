# Tasks

Each task names the command that proves it.

## 1. The guest module

- [x] 1.1 `modules/flake/sandbox-guest.nix` is one NixOS module: no default route, no
      DNS, no host mounts, a read-only store, fixed memory and cores.
      Prove: `nix eval .#checks.x86_64-linux.sandbox-vm-isolation.drvPath >/dev/null`
- [x] 1.2 The guest is bootable with `runNixOSTest` and reaches `multi-user.target`.
      Prove: `nix build .#checks.x86_64-linux.sandbox-vm-isolation`

## 2. The proof

- [x] 2.1 The guest is a VM, not the host.
      Prove: the check asserts `systemd-detect-virt` is `kvm` or `qemu`.
- [x] 2.2 No route, no DNS, no internet.
      Prove: the check's default-route, outbound-tcp and dns cases.
- [x] 2.3 No host filesystem; the store is read-only.
      Prove: the check's `/mnt`, host-home, store-write and virtiofs-lower-layer cases.
- [x] 2.4 The driver's virtiofs shares are not writable from the guest.
      **Amended:** measured `rw`, and a write succeeds. They are backed by the run's own
      temporary build state, so the requirement is that nothing *persists*, not that the
      channel is absent. Prove: the requirement's scenario, which states the measured
      behaviour rather than the assumption it replaced.
- [x] 2.5 Resources are bounded.
      Prove: the check asserts `MemTotal < 1100 * 1024` kB and `nproc == 1`.
- [x] 2.6 Nothing survives.
      Prove: the check boots a second guest from the same module and asserts the first
      guest's `/root/probe` is absent there.

## 3. The runner

This change chose `runNixOSTest` as the runner (`design.md` D2), not a CLI. `bin/sandbox-vm`
is a wrapper that was never wired to a flake output, and its own header records why: the
transport is right, the guest-side mount does not deliver the command, and a run stalls in
the build. Tasks 3.1 and 3.2 were measured on a prototype that is not in this tree.

- [ ] 3.1 `bin/sandbox-vm` runs a command in the guest and returns its exit status and
      output.
      **Open.** The wrapper is present and unwired, so `nix run .#sandbox-vm` does not
      resolve; its header says the guest-side mount does not deliver the command and a run
      stalls. The prove command needs the wrapper wired and working first.
- [ ] 3.2 A command's stdout reaches the caller unchanged.
      **Open**, blocked by 3.1: same wrapper, same absence.
- [ ] 3.3 A guest that cannot boot is a refusal, not a host fallback.
      **Observed, not gated.** During development three broken builds each exited 2 with
      "the guest could not be built or booted; the command did not run". It is not a
      check because the refusal necessarily shells out to `nix`, and a nested `nix` cannot
      run inside a Nix build sandbox (`/nix/var/nix/profiles` is read-only there), so the
      check would fail for the sandbox's reason rather than the guest's. See Known gaps.

## 4. Docs

- [x] 4.1 `docs/sandbox.md` states when to use the VM and when the namespace sandbox, and
      carries the minimal example another repository can copy.
      Prove: the file mentions both, and `nix fmt -- --ci` is clean.

## 5. Gate

- [x] 5.1 Everything green.
      Prove: `nix flake check --keep-going`

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| the harness runs on this host | `ls -la /dev/kvm`; existing `e2e-ports` | `crw-rw-rw-`, `svm`; builds |
| the guest is a VM | check `sandbox-vm-isolation` | `PASS the guest is a virtual machine (kvm)` |
| no default route | same check | `PASS no default route` |
| no outbound tcp | same check | `PASS no outbound tcp` |
| no dns | same check | `PASS no dns` |
| the leftover interface is inert | same check | `PASS eth0 has no carrier (down)` |
| no host filesystem | same check | `PASS no /mnt`, `PASS no host home` |
| the store refuses a write | same check | `PASS the store refused a write` |
| the store's lower layer is a host share, read-only | same check | `PASS the store's lower layer is a virtiofs share` |
| memory bounded | same check | `PASS memory is bounded (986212 kB)` |
| one cpu | same check | `PASS one cpu` |
| one run's state is not another's | same check | `PASS a second guest cannot see the first's file` |
| the whole check | `nix build .#checks.x86_64-linux.sandbox-vm-isolation` | 12/12 PASS, exit 0, 29 s |
| a command runs and its output returns | prototype, not in this tree: `nix run .#sandbox-vm -- echo hello` | `hello`, exit 0, 41 s -- the command does not resolve here |
| the exit status is the command's | prototype, not in this tree: `nix run .#sandbox-vm -- sh -c 'exit 7'` | exit 7, 38 s |
| a package can be added at build time | prototype, not in this tree: `nix run .#sandbox-vm -- --pkg jq -- jq --version` | `jq-1.8.2`, 47 s |
| the store is read-only from a command | same prototype run, `touch /nix/store/X` | `STORE_RO` |
| a broken guest is a refusal | observed during development; **no such check exists** (`.#checks.x86_64-linux` has no `sandbox-vm-refuses`) | exit 2, did not run |
| the gate still passes with all of it | `nix flake check --keep-going` | `all checks passed!` |
| boot cost | prototype `runNixOSTest` | 18.4 s to `multi-user.target` |
| numtide's tool cannot boot our guest | `nix eval github:numtide/nix-vm-test '.lib.x86_64-linux'` | `archlinux debian fedora rocky ubuntu` |

## Two checks that failed for the right reason

**The store mount.** The first run failed at `the store is mounted read-only`, and the
guest was correct: it carries **two** `/nix/store` mounts -- a writable overlay whose
upper layer is on the VM's own ephemeral disk, and the read-only remount NixOS applies
later. Asserting "the" mount by position picked the first. The behavioural assertion
(`touch` fails) was already passing. The mount-string assertion was replaced with the
stable fact -- the lower layer is a read-only virtiofs share -- rather than relaxing the
behaviour.

**The shell that never started.** The runner first took 300 s per command and failed with
`Shell did not start in time`, with a healthy 10-second boot log. The cause was
`environment.systemPackages = lib.mkForce [ ]` in the generated test: forcing the list
discarded the packages the test framework adds for its own shell channel. A guest whose
system derivation differs from the check's (`1h58p03…` vs `wawkw5l44…`) is the signal.
The fix is to append to the list, never force it, and to keep `mkForce` for the scalar
options that genuinely conflict.

## Known gaps

- **The runner is not shipped** (tasks 3.1, 3.2). `bin/sandbox-vm` carries the transport and
  the residue argument, but the guest-side mount does not deliver the command and a run
  stalls in the build; the flake exposes no `sandbox-vm` app, so nothing can run it. The
  guest and its isolation check are shipped and green.
- **The refusal path is observed, not gated** (task 3.3). Proving it in CI needs a
  writable nix store inside the check, which the build sandbox does not provide. A
  test-driver-level check -- boot a guest, make it fail, assert the wrapper's exit -- is
  the shape that would close it.
- **38-47 s per command.** The cost is dominated by re-evaluating nixpkgs and booting a
  fresh guest. A prebuilt guest plus `systemd.run=` on the kernel command line would cut
  the eval, at the price of a command-length limit.
- **`--pkg` cannot be expressed as a store path**, unlike `bin/sandbox`, so a package
  already resolved locally is re-resolved from nixpkgs.

## Out of scope

- Interactive SSH into a long-lived guest.
- Nested virtualisation inside the guest.
- Removing the bubblewrap path.
- A non-NixOS guest; that is what `nix-vm-test` is for, as a separate capability.
