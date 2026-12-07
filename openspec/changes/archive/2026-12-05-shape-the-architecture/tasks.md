# Tasks

Each task names the command that proves it. The repository gate is `./bin/gate`.

## 1. The rules, red first

- [x] 1.1 The check exists and fails on today's tree, naming both violations.
      Prove: `nix build --no-link .#checks.x86_64-linux.shape` → non-zero, and its output
      names `luninet.nix` and `sops/escrow/workstation.age`
- [x] 1.2 Both violations are fixed: the root holds only entry points, and the escrow check
      derives its paths from `machines/`.
      Prove: `nix build --no-link .#checks.x86_64-linux.shape` → exit 0; `ls *.nix` → three
- [x] 1.3 The check bites: an orphan planted in `modules/` turns it red, and removing it
      turns it green again.
      Prove: `touch modules/orphan.nix && nix build --no-link .#checks.x86_64-linux.shape`
      → non-zero naming `modules/orphan.nix`; `rm` it → exit 0

## 2. The map

- [x] 2.1 `nix build .#architecture` emits the Mermaid graph and the JSON model.
      Prove: `nix build .#architecture && grep -c 'graph LR' result/architecture.md &&
      test -s result/architecture.json && grep -q workstation result/architecture.json`
      Corrected 2026-12-06: `--no-link` creates no `result`, so the command as first
      written could not have produced what the row below records. The JSON half was added
      the same day: the task claims both artefacts, and the first correction only checked
      the Markdown.
- [x] 2.2 Every domain and machine is a node, and the check refuses a map that lost one.
      Prove: `nix build --no-link .#checks.x86_64-linux.architecture`; then delete a machine
      node from the generator and watch it fail

## 3. The record

- [x] 3.1 `AGENTS.md` states each rule beside its row and names the check.
      Prove: `grep -n 'checks.shape' AGENTS.md`
- [x] 3.2 The whole gate is green and the change is archived.
      Prove: `./bin/gate` → all checks passed; `ls openspec/changes/` → no shape-the-architecture

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| The rules fail on the tree as found | `nix build --no-link .#checks.x86_64-linux.shape` | exit 1: `R1 luninet.nix sits at the root`, `R3 modules/flake/tests.nix modules/flake/repo-checks.nix name the machine 'workstation'` |
| The tree passes once both are fixed | same | exit 0, `shape: 34 files, every rule holds` |
| R2 catches dead code | `printf … > modules/orphan.nix; git add; nix build …` | exit 1, `R2 modules/orphan.nix is referenced by no other file`; removed → exit 0 |
| The map renders | `nix build .#architecture` | `result/architecture.md` with `graph LR`, 33 nodes and 6 edges from `clan.nix` |
| The map cannot go blind | drop the machines subgraph, rebuild | exit 1, `architecture: workstation has no node in the map` |
| The gate holds | `./bin/gate` | exit 0, 33 checks |

## What these proofs cannot show

- R2 is a reference test, not a reachability test: a file named in a comment passes it. The
  check cannot tell an import from a mention.
- The map shows what `clan.nix` declares and what the tree holds. It does not show which
  options a module sets, so it answers "what plugs into what", not "where is this setting
  configured".
- `checks.shape` reads the tracked tree. A file that is staged but not committed is visible to
  the gate locally and absent in CI, which is the normal git flake difference.
