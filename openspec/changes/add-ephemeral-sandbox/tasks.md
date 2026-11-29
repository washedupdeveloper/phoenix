# Tasks

Each task names the command that proves it. `nix flake check --keep-going` is the
repo gate and must stay green.

## 1. Expose the app

- [x] 1.1 `modules/flake/sandbox.nix` declares `apps.sandbox` and puts `sandbox` on the
      devshell `PATH`.
      Prove: `nix run .#sandbox -- --help` prints the usage block and exits 0.
- [x] 1.2 The app carries bubblewrap, bash and coreutils as its own runtime inputs, so it
      needs no ambient `PATH`.
      Prove: `nix run .#sandbox -- --help` in a shell with no `nixpkgs` on PATH still runs.

## 2. Build the argv

- [x] 2.1 The runner builds one bubblewrap argv from its options, so the boundary can be
      inspected without starting a process.
      Prove: `nix run .#sandbox -- --print-argv -- true` prints one argv line.
- [x] 2.2 Strict mode unshares every namespace, clears the environment, binds the system
      read-only and pins the hostname.
      Prove: the printed argv contains `--unshare-all`, `--hostname sandbox`,
      `--clearenv` and `--ro-bind / /`.

## 3. Prove the boundary

- [x] 3.1 A write outside scratch fails and the host is unchanged.
      Prove: `nix build .#checks.x86_64-linux.sandbox-boundary-writes`.
- [x] 3.2 A write inside scratch succeeds and vanishes.
      Prove: the same check (`/tmp/scratch-probe` is written and readable inside, and the
      host marker is absent after).
- [x] 3.3 The network is absent by default and the opt-in is announced.
      Prove: `nix build .#checks.x86_64-linux.sandbox-boundary-network`.
- [x] 3.4 The user's home, `/root` and `/mnt/c` are masked; the work tree is not.
      Prove: `nix build .#checks.x86_64-linux.sandbox-boundary-masks`.
- [x] 3.5 A declared package runs inside; an undeclared one does not.
      Prove: `nix build .#checks.x86_64-linux.sandbox-boundary-packages`.
- [x] 3.6 A timeout kills the command and leaves nothing behind.
      Prove: `nix build .#checks.x86_64-linux.sandbox-boundary-timeout`.
- [x] 3.7 A missing bubblewrap refuses instead of running unconfined.
      Prove: `nix build .#checks.x86_64-linux.sandbox-refuses-without-bwrap`.

## 4. Wire the gate

- [x] 4.1 The boundary checks are `checks.<system>.*` so `nix flake check` runs them.
      Prove: `nix flake check --keep-going` builds all eight.
- [x] 4.2 The devshell exposes `sandbox`.
      Prove: `nix develop -c sandbox -- true` exits 0.

## 5. Document the adoption

- [x] 5.1 `docs/sandbox.md` states what the boundary does and does not cover, and how the
      agent should reach for it.
      Prove: `nix fmt -- --ci` is clean and the file is linked from `README.md`.

## Evidence

Measured on this machine, WSL2 NixOS x86_64, 2026-11-29.

| Claim | Command | Result |
| --- | --- | --- |
| all eight boundary checks pass | `nix build --no-link .#checks.x86_64-linux.sandbox-boundary-*` | exit 0, eight output paths |
| a write to `/`, `/etc` or the store is refused | check `sandbox-boundary-writes` | `Read-only file system` ×3 |
| the private `$HOME` write does not reach the host | check `sandbox-boundary-writes` | host marker absent |
| no interface but loopback | check `sandbox-boundary-namespaces` | `devs=… lo` |
| the host hostname does not leak | check `sandbox-boundary-namespaces` | `hostname=sandbox` |
| the process tree is private | check `sandbox-boundary-namespaces` | 5 pids vs 40 on the host |
| the default run cannot open a socket | check `sandbox-boundary-network` | `/dev/tcp` refused |
| `--share-net` reaches the network | run by hand, outside a build | `TCP: CONNECTED` (and `refused/unreachable` without it) |
| `--worktree` discards its writes | check `sandbox-boundary-worktree` | host file unchanged, created file absent |
| a killed command leaves nothing | check `sandbox-boundary-timeout` | exit non-zero, host marker absent |
| the raw script refuses without bwrap | check `sandbox-refuses-without-bwrap` | exit 2, message names bubblewrap |
| the packaged app is self-contained | check `sandbox-refuses-without-bwrap` | runs with an empty environment |

The `--share-net` connectivity row is the one that cannot live in the gate: a Nix
build has no network namespace to share, so the assertion there would test the
builder rather than the sandbox.

## Out of scope

- Replacing `nix build` as the boundary for anything expressible as a derivation.
- A seccomp filter or a network policy engine.
- Changing `terminal.backend` for the Hermes agent itself; that is a separate decision,
  and on Windows there is no bubblewrap to point it at.

## 6. Wipe and devshell (added after measurement)

- [x] 6.1 A write to `$HOME`, `$TMPDIR` or `/tmp` does not reach the host.
      Prove: `nix build .#checks.x86_64-linux.sandbox-leaves-nothing`
- [x] 6.2 The caller's home is the control, so the check cannot pass by doing nothing.
      Prove: the same check fails if the control file changes
- [x] 6.3 The project's devshell can be put on `PATH`.
      Prove: `sandbox --devshell -- sh -c 'command -v nix'` prints a store path
- [x] 6.4 The caller's ambient `PATH` does not leak into the sandbox.
      Prove: measured 31 `/mnt/c` entries before the filter, 0 after
- [x] 6.5 One battery covers every claim in a single run.
      Prove: 21 scenarios, `PASS: 21 FAIL: 0`, exit 0

| a write to HOME does not reach the host | `sandbox-leaves-nothing` | `PASS` |
| a write to TMPDIR or /tmp does not reach the host | same check | `PASS` |
| the control file is unchanged (the check is not a no-op) | same check | `PASS` |
| HOME inside the sandbox is its own /tmp | battery | `HOME is redirected` |
| a devshell tool resolves inside the sandbox | battery | `/nix/store/…-nix-2.34.8/bin/nix` |
| the caller's PATH does not leak in | battery | 31 non-store entries before, 0 after |
| a killed run leaves nothing | battery | exit 124, no file, no new scratch |
| the whole battery | `bash battery.sh` | 21 PASS, 0 FAIL, exit 0 |
