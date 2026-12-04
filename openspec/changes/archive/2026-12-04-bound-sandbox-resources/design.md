# Design

## D1. A ceiling is a cgroup, and a cgroup needs a scope

`systemd-run --user --scope -p MemoryMax=… -p MemorySwapMax=0 -p TasksMax=… -- bwrap …`.
The sandbox is not a long-lived service, so a transient scope is the cheapest thing that
creates a cgroup for the process tree and removes it afterwards.

**Measured, and each of these changed the implementation:**

| Fact | Consequence |
| --- | --- |
| `MemoryMax` bounds resident pages; with swap the kernel moves them out and the process survives 1 GiB under a 256 MiB cap | `MemorySwapMax=0` is required, not optional |
| `systemd-run --scope` applies properties after the child starts | a fast allocation can precede them; the behavioural test must touch memory, not just allocate it |
| a service with `--pipe --wait` did not enforce either | the race was not the cause; swap was |
| `writeShellApplication` replaces `PATH` with its own inputs | `systemd` must be a `runtimeInput` or the ceiling silently does not apply |
| a build sandbox has no session bus | the branch is chosen with `SANDBOX_SCOPE=always\|never`, so both are assertable in the gate |

## D2. The gate asserts the argv, and the ceiling is measured by hand

The sandbox module's rule is behavioural assertions. A cgroup ceiling cannot be exercised
inside a build sandbox — there is no user manager to create the scope — so
`sandbox-limits-applied` asserts the argv the wrapper would exec, and the behaviour (1 GiB
under 256 MiB terminated, 64 MiB passes) is recorded in ADR-0006. Stated, not implied.

`sandbox-limits-absent-noted` is behavioural: the note must reach stderr when the scope is
unavailable.

## D3. The VM tier is withdrawn, not deferred

It cost a VM boot on every gate, its runner never delivered a command, and it removed one
hole — the shared kernel — that matters only for adversarial code. ADR-0006 records the
boot and per-command measurements, the two failures (`mkForce` on `systemPackages`, the two
`/nix/store` mounts) and the transport problem, so a future attempt starts from evidence.

## D4. What is not touched

The namespace set, the credential masks, the store mount, the network default, and every
existing `sandbox-boundary-*` check. This adds a ceiling; it relaxes nothing.
