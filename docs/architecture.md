# Architecture

Derived by `nix build .#architecture` from `clan.nix` and the tree, and asserted by
`checks.architecture`. Do not edit it: a map that is written by hand is true until the
next move.

```mermaid
graph LR
subgraph flake["modules/flake — 16 files, once per system"]
  architecture_nix["architecture.nix"]
  atomvm_nix["atomvm.nix"]
  checks_nix["checks.nix"]
  devshell_nix["devshell.nix"]
  git_hooks_nix["git-hooks.nix"]
  map_eval_nix["map-eval.nix"]
  nix_topology_nix["nix-topology.nix"]
  openspec_nix["openspec.nix"]
  packages_nix["packages.nix"]
  repo_checks_nix["repo-checks.nix"]
  runner_nix["runner.nix"]
  sandbox_checks_nix["sandbox-checks.nix"]
  sandbox_nix["sandbox.nix"]
  shape_nix["shape.nix"]
  tests_nix["tests.nix"]
  treefmt_nix["treefmt.nix"]
  end

subgraph services["modules/clanServices — 6 services, per machine set"]
  base_system["base-system"]
  wsl["wsl"]
  importer["importer"]
  mycelium["mycelium"]
  sshd["sshd"]
  users["users"]
  end

subgraph home["modules/home — 3 files, per user"]
  git_nix["git.nix"]
  jj_nix["jj.nix"]
  shell_nix["shell.nix"]
  end

subgraph machines["machines — 1"]
  workstation["workstation"]
  end

  base_system -->|"base-system"| workstation
  importer -->|"imports"| workstation
  mycelium -->|"mycelium"| workstation
  sshd -->|"sshd-with-certs"| workstation
  users -->|"user-nixolotl"| workstation
  users -->|"user-root"| workstation
  wsl -->|"wsl"| workstation
```

| Domain | Audience | Kept there by | Files | Contents |
| --- | --- | --- | --- | --- |
| `modules/flake/` | once per system | R3 | 16 | `architecture.nix`, `atomvm.nix`, `checks.nix`, `devshell.nix`, `git-hooks.nix`, `map-eval.nix`, `nix-topology.nix`, `openspec.nix`, `packages.nix`, `repo-checks.nix`, `runner.nix`, `sandbox-checks.nix`, `sandbox.nix`, `shape.nix`, `tests.nix`, `treefmt.nix` |
| `modules/clanServices/` | per machine set | R4 | 6 | `base-system`, `wsl`, `importer`, `mycelium`, `sshd`, `users` |
| `modules/home/` | per user | R6 | 3 | `git.nix`, `jj.nix`, `shell.nix` |
| `machines/` | per machine | R5 | 1 | `workstation` |

## What the edges mean

An edge runs from a clan service to each machine whose tags select it, labelled with the
instance name. It is read from `clan.nix`: the tag decides the target, so a service that
reaches nothing draws nothing.

## The rules behind the columns

`checks.shape` enforces the placement and fails the gate naming the file:

- **R1** only `flake.nix`, `clan.nix` and `topology.nix` sit at the root.
- **R2** every `.nix` file is referenced by another one.
- **R3** `modules/flake/` names no machine; it is evaluated once, for all of them.
- **R4** a clan service does not reach into another.
- **R5** one machine does not reach into another.
- **R6** every `modules/home/*.nix` is imported by `modules/home/default.nix`.
