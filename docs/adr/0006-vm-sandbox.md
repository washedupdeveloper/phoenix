# ADR-0006: One boundary — bubblewrap with real ceilings — and no VM tier

**Status:** Accepted · 2026-12-04

**Decision.** The repository ships exactly one sandbox: `bin/sandbox`, bubblewrap with
masked credentials, an unshared network, a read-only store, and now a memory and task
ceiling through a user systemd scope. The NixOS-guest tier, its isolation check, its runner
and its change record are deleted.

## What the VM was for, and what actually closed it

The change that proposed a guest (`2026-11-30` → withdrawn) named three holes in the
namespace sandbox. Measured against the sandbox as it stands:

| Hole | Then | Now |
| --- | --- | --- |
| The host store is writable through the daemon | `/nix/var/nix/daemon-socket/socket` reachable and world-writable inside | **closed**: the directory is a tmpfs inside (`ls` shows it empty) and a store write fails with `Read-only file system` |
| No resource isolation | `pids.max=max`, `memory.max=max` | **closed**: the run goes through `systemd-run --user --scope` with `MemoryMax`, `MemorySwapMax=0`, `TasksMax` |
| One kernel | shared | **open, and accepted**: this sandbox runs code you chose, not code an adversary chose |

The daemon hole was closed by a `--tmpfs` over the socket directory, which the sandbox
already carried before the VM change was written — the change's measurement predates it.

## The ceiling, measured rather than declared

`memory.max` alone is not a memory ceiling. It bounds *resident* pages, and with 8 GB of
swap the kernel moves them out instead of killing the process:

| Run | Result |
| --- | --- |
| 1 GiB touched under `MemoryMax=256M`, swap available | **completed** — the ceiling did nothing |
| 1 GiB touched under `MemoryMax=256M -p MemorySwapMax=0` | **terminated** (exit 143) |
| 64 MiB touched under the same 256 MiB cap | completed |
| `MemoryMax=256M` inside `bwrap --unshare-all` | terminated, once `MemorySwapMax=0` was set |

Two follow-on facts, each of which cost a measurement: `systemd-run --scope` applies the
properties after the child starts, so a fast allocation can beat them (a service with
`--pipe --wait` did not help, which is what led to the swap finding); and
`writeShellApplication` replaces `PATH` with its own inputs, so `systemd-run` had to be
declared in `runtimeInputs` — without it the wrapper silently took the unbounded branch.

The branch is chosen through `SANDBOX_SCOPE=always|never`, a documented seam, because a
build sandbox has no session bus and the gate must be able to assert both.

## Why the VM tier was withdrawn

| | |
| --- | --- |
| Boot | 18.4 s to `multi-user.target` |
| Per command | 38–47 s, dominated by evaluating nixpkgs and booting |
| Shipped | the guest and its isolation check; the runner never delivered a command into the guest and stalled in the build |
| Gate cost | one VM boot on every `nix flake check`, for a boundary no command could cross |

Against that, it removes one hole — the shared kernel — that matters only if the code is
adversarial. The sandbox's stated purpose is running *your own* ad-hoc code without
residue.

## For a future implementation

Start here rather than from scratch. The parts that worked:

- `pkgs.testers.runNixOSTest` with a plain guest module is the whole mechanism; numtide's
  `nix-vm-test` cannot boot a NixOS guest (`nix eval github:numtide/nix-vm-test
  '.lib.x86_64-linux'` → archlinux, debian, fedora, rocky, ubuntu only).
- The guest module is self-contained and has no dependency on this repository.

The two failures worth inheriting:

- **`environment.systemPackages = lib.mkForce [ ]` starves the test harness's own shell
  channel.** Symptom: `Shell did not start in time` after a healthy 10-second boot, and a
  guest system derivation that differs from the check's. Append to the list; never force it.
- **The guest carries two `/nix/store` mounts** — a writable overlay whose upper layer is
  the VM's ephemeral disk, then the read-only remount. Asserting "the" mount by position
  picks the wrong one; assert the behaviour (`touch` fails) or the stable fact (the lower
  layer is a read-only virtiofs share).

The part that did not work: **delivering the command**. The transport was correct (stdin,
never argv, never the store), but the guest-side mount did not hand it to the process and a
run stalled in the build. A future attempt should start from a prebuilt guest plus
`systemd.run=` on the kernel command line, which also removes the nixpkgs evaluation from
the per-command cost — at the price of a command-length limit.

## What would change this decision

Untrusted or adversarial code, a multi-tenant host, or a need to contain something a kernel
bug would escalate. None applies to a workstation running its owner's scripts.
