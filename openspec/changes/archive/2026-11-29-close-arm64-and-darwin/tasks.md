# Tasks

Each task names the command that proves it.

## 1. The flake

- [x] 1.1 `systems` is `[ "x86_64-linux" ]`.
      Prove: `sed -n '/systems = \[/,/\];/p' flake.nix`
- [x] 1.2 The `nixos-raspberrypi` input, its `specialArgs` wiring and its lock entry are gone.
      Prove: `grep -c raspberry flake.nix flake.lock` → `0 0`
- [x] 1.3 The Pi template and its clan registration are gone.
      Prove: `ls templates/machine` → `bare-metal-x86`
- [x] 1.4 `workstation` registers no `aarch64-linux` binfmt emulation.
      Prove: `nix eval --raw .#nixosConfigurations.workstation.config.boot.binfmt.emulatedSystems`

## 2. The guard still holds

- [x] 2.1 The systems assertion passes with one system and one template.
      Prove: `nix build .#checks.x86_64-linux.unit-flake`
- [x] 2.2 Every declared system still has a devshell and checks.
      Prove: the same check

## 3. Docs

- [x] 3.1 No document claims two platforms as the current state.
      Prove: `grep -rn 'aarch64-linux' docs/*.md`
- [x] 3.2 `docs/platform-scope.md` states the three-step restore.
      Prove: the file exists, is linked from `README.md`, and `nix fmt -- --ci` is clean.

## 4. Gate

- [x] 4.1 Everything green.
      Prove: `nix flake check --keep-going`

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| one declared system | `sed -n '/systems = \[/,/\];/p' flake.nix` | `"x86_64-linux"` only |
| no arm64 input anywhere | `grep -c raspberry flake.nix flake.lock` | `0 0` |
| the template is retired | `ls templates/machine`; `grep -A6 'templates.machine = {' clan.nix` | `bare-metal-x86` only |
| no emulation registered | `nix eval --raw .#nixosConfigurations.workstation.config.boot.binfmt.emulatedSystems` | empty |
| one machine, unchanged | `nix eval --raw .#nixosConfigurations --apply 'cs: builtins.concatStringsSep " " (builtins.attrNames cs)'` | `workstation` |
| the whole gate | `nix flake check --keep-going` | `all checks passed!`, 27 checks in `checks.x86_64-linux` |
| the docs stopped claiming two platforms | `grep -rn 'aarch64-linux' docs/*.md` | only `platform-scope.md`, `milestone.md` history and `recommendations.md` |

## Out of scope

- Collapsing the CI matrix; it stays a matrix of one so a second platform is an entry.
- Any change in the review-council repository beyond its own `systems` line.
