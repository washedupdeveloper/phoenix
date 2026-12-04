# Proposal: a ceiling on what a sandboxed command may consume, and one boundary instead of two

## Why

The namespace sandbox unshares mounts, PIDs, IPC, UTS, cgroup and the network, and masks
credentials — and then lets the command take the whole host: `pids.max=max`,
`memory.max=max`. A fork bomb or an OOM inside `sandbox` is an event on the workstation.

A NixOS-guest tier was written to close that and the shared kernel at once. It never
shipped its runner, cost 18.4 s to boot and 38–47 s per command, and put a VM on the gate
for a boundary no command could cross. It is withdrawn (ADR-0006).

## What Changes

- `bin/sandbox` runs under a user systemd scope with `MemoryMax` (default 2G),
  `MemorySwapMax=0` and `TasksMax` (default 256). New flags `--mem`, `--tasks`,
  `--no-limits`.
- When no session bus is available the run is unbounded **and says so** on stderr; the
  branch is selected with `SANDBOX_SCOPE=always|never`, a documented seam, so the gate can
  assert both without a bus.
- `systemd` joins the wrapper's `runtimeInputs`: `writeShellApplication` replaces `PATH`, so
  without it `systemd-run` was invisible and the ceiling silently did not apply.
- The VM tier — guest module, isolation check, runner, and its open change — is deleted.
  ADR-0006 keeps the design, the measurements, and the two failures worth inheriting.

## Impact

- `bin/sandbox`, `modules/flake/sandbox.nix`, `modules/flake/sandbox-checks.nix`.
- Checks: one VM boot leaves the gate, two argv checks join it.
- No change to what a sandboxed command can reach; only to what it may consume.
