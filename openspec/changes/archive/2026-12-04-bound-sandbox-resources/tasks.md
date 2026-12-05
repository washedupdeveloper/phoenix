# Tasks

Each task names the command that proves it. The repo gate is `nix flake check --keep-going`.

## 1. The ceiling

- [x] 1.1 A run goes through a user scope with a memory, swap and task ceiling.
      Prove: `SANDBOX_SCOPE=always nix run .#sandbox -- --print-argv -- true` names
      `MemoryMax`, `MemorySwapMax=0` and `TasksMax`
- [x] 1.2 The ceiling holds: 1 GiB touched under 256 MiB is terminated, 64 MiB passes.
      Prove: `nix run .#sandbox -- --pkg python3 --mem 256M -- python3 -c '…touch 1G…'` → exit 143
- [x] 1.3 The absence of a scope is announced, not silent.
      Prove: `SANDBOX_SCOPE=never nix run .#sandbox -- --print-argv -- true` → the note on stderr

## 2. The VM tier leaves

- [x] 2.1 Guest module, isolation check, runner and the open change are gone.
      Prove: `test ! -e modules/flake/vm-sandbox.nix && test ! -e bin/sandbox-vm && test ! -d openspec/changes/vm-sandbox`
- [x] 2.2 The design, the measurements and the failures are recorded.
      Prove: `grep -n 'For a future implementation' docs/adr/0006-vm-sandbox.md`

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| Scope wrapper with all three properties | `SANDBOX_SCOPE=always … --print-argv -- true` | `systemd-run … -p MemoryMax=2G -p MemorySwapMax=0 -p TasksMax=256` |
| 1 GiB under 256 MiB ends | `… --mem 256M -- python3 …touch 1G…` | exit 143 |
| 64 MiB under 256 MiB completes | same, 64 MiB | `TOUCHED 64M` |
| Unbounded run is announced | `SANDBOX_SCOPE=never … --print-argv` | note on stderr, plain bwrap argv |
| The VM tier is gone | `ls modules/flake` / `ls bin` / `ls openspec/changes` | no guest, no runner, no change |
