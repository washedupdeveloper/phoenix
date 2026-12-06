# Tasks

Each task names the command that proves it.

## 1. Red first

- [x] 1.1 `checks.map-eval` exists and fails on the previous generator, naming its reads.
      Prove: `nix build --no-link .#checks.x86_64-linux.map-eval` on `685be36` → non-zero,
      naming `import ../../clan.nix` and three `readDir` calls
- [x] 1.2 The generator reads the flake, not the tree.
      Prove: same command → exit 0

## 2. From the evaluation

- [x] 2.1 Machines, services, users and the inputs they are built from are nodes.
      Prove: `nix build .#architecture`; the page contains `workstation`, `nixolotl`,
      `clan-core`, `mycelium` — 11 nodes
- [x] 2.2 Edges are relations the evaluation decided, and the check recomputes them.
      Prove: `nix build --no-link .#checks.x86_64-linux.architecture` → exit 0; 15 edges
- [x] 2.3 No repository path or machine name appears in the generator.
      Prove: `nix build --no-link .#checks.x86_64-linux.map-eval` → exit 0

## 3. Record

- [x] 3.1 `docs/architecture.md` states what the map shows and what it cannot.
      Prove: `grep -n 'What it cannot show' docs/architecture.md`
- [x] 3.2 Gate green, change archived.
      Prove: `./bin/gate` → exit 0

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| The old generator read the tree | `nix build --no-link .#checks.x86_64-linux.map-eval` at `685be36` | exit 1: `clan = import ../../clan.nix`, `readDir` ×3 |
| The new one does not | same | exit 0 |
| The map is built from the flake | `nix build .#architecture` | 11 nodes: 2 inputs, 7 services, 1 machine, 1 user; 15 edges |
| Tiles keep their gaps | geometry of `architecture.svg` | min gap 10px (services), 18px (inputs) |
| The committed page matches | `nix build --no-link .#checks.x86_64-linux.architecture` | exit 0 |

## What these proofs cannot show

- A second, unrelated flake. The generator reads only `config.flake` and `inputs`, and
  `map-eval` refuses a repository path, but no foreign flake was built here.
- Per-file attribution: `options.*.definitionsWithLocations` forces defaults that throw on
  this platform (`boot.uki`, `services.soundmodem`) and `builtins.tryEval` does not contain
  them. Recorded in `docs/architecture.md` and in the proposal.
