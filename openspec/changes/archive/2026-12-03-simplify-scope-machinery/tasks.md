# Tasks

Each task names the command that proves it. The repo gate is `nix flake check --keep-going`.

## 1. The machinery is gone

- [x] 1.1 `lib/scope.nix` and `modules/aspects.nix` are deleted and nothing imports them.
- [x] 1.2 Their unit groups are gone, so the generated checks drop by two.

## 2. Housekeeping is baseline

- [x] 2.1 `base-system` applies `nix.gc.automatic = false`, `programs.nix-ld` and
      `programs.nh`; the machine still receives them.
- [x] 2.2 The flake path reaches it through `specialArgs`, not a hardcoded path — and every
      other evaluation path states it too (D6).

## 3. One seam

- [x] 3.1 Exactly one `importer` instance remains, carrying every module set.
- [x] 3.2 Every module set still reaches the machine.

## 4. The record is honest

- [x] 4.1 ADR-0005 states the rejection and keeps the trap.
- [x] 4.2 `docs/scope-evidence.md` is deleted; `AGENTS.md` has no `lib/` row and states the
      scope model in four lines.

## 5. It changes nothing on the machine

- [x] 5.1 The workstation's closure differs only by the source path (the deleted files).
- [x] 5.2 The gate passes, including the three e2e VMs.

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| Nothing imports the deleted files | `grep -rn 'lib/scope.nix\|modules/aspects.nix' --include='*.nix' .` (excluding `openspec/`) | 0 hits |
| Two checks gone | `nix eval .#checks.x86_64-linux --apply 'cs: builtins.length (builtins.attrNames cs)'` | 29 (was 31) |
| Housekeeping reaches the machine | `nix eval …workstation.config.{programs.nh.enable,nix.gc.automatic,programs.nix-ld.enable}` | {"flake":"/nix/store/60j8vikp5667bkpqmvsp6j3k4h8q9c9j-source","gc":false,"hmu":["nixolotl"],"nh":true,"nixld":true} |
| One importer instance | `grep -c 'module.name = "importer"' clan.nix` | 1 |
| No machine output changed | `nix store diff-closures <baseline> <head>` | source: [31;1m44.2 KiB[0m |
| Gate | `nix flake check --keep-going` | exit 0, `vm-test-run-base-system` built |
