# Tasks

Each task names the command that proves it.

## 1. Red first

- [ ] 1.1 `checks.map-eval` exists and fails on the current generator, naming `readDir`.
      Prove: `nix build --no-link .#checks.x86_64-linux.map-eval` → non-zero
- [ ] 1.2 The generator no longer reads the tree or imports `clan.nix`.
      Prove: same command → exit 0

## 2. From the evaluation

- [ ] 2.1 Machines, instances, users and inputs are nodes.
      Prove: `nix build .#architecture` and grep the page for each name
- [ ] 2.2 Edges are tag membership, recomputed independently in a test.
      Prove: `nix build --no-link .#checks.x86_64-linux.architecture`
- [ ] 2.3 The map builds for a second flake with no phoenix-specific strings.
      Prove: build the fixture and grep the output for `workstation`

## 3. Record

- [ ] 3.1 `docs/architecture.md` explains what the map can and cannot show.
      Prove: `grep -n 'cannot' docs/architecture.md`
- [ ] 3.2 Gate green, change archived.
      Prove: `./bin/gate`
