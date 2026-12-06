# Proposal: one axis for where a file lives, enforced, and a map derived from it

## Why

The layout is four audiences — `modules/flake/` (once per system), `modules/clanServices/`
(per machine set), `modules/home/` (per user), `machines/<name>/` (per machine) — and
`AGENTS.md` states it as a table. Nothing enforces it, and a rule enforced by remembering is
a rule that breaks quietly; `repo-secrets` exists for the same reason.

Measured on `f52fce8`, two files already sit outside the model:

- `luninet.nix`, 38 lines at the repository root: a data adapter that reads the pinned
  `luninet` input and returns this machine's peers. It is imported by
  `machines/workstation/configuration.nix`, which passes the peer name -- so it is a
  per-machine concern with no per-machine home, and the only place it could go was the root.
- `modules/flake/repo-checks.nix` names `sops/escrow/workstation.age`. A per-system check
  that knows one machine cannot check a second machine's escrow, and nothing says so.

The map has the same problem in the other direction. `topology.nix` is a diagram of the
network that is *computed* from the model, so it cannot drift from what the machines do.
The architecture has no equivalent: `AGENTS.md` is prose, and prose about a layout is true
until the next move.

## What Changes

- `checks.shape` — six placement rules over the source tree, each naming the file that
  breaks it: every `.nix` file is referenced by another one; only three files may sit at the
  root; `modules/flake/` may not name a machine; a clan service may not reach into another;
  a machine may not reach into another; every `modules/home/*.nix` is imported by
  `modules/home/default.nix`.
- `packages.architecture` — a Mermaid map and a JSON model, derived from the evaluated clan
  inventory and the file tree. `checks.architecture` asserts every domain and every machine
  appears in it, so the picture is a gate output rather than a drawing.
- The two violations are fixed: `luninet.nix` leaves `main` (it stays on `feat/luninet`),
  and the escrow check derives its paths from `machines/` instead of naming one.
- `AGENTS.md` gains the rule beside each row of the layout table, and points at the check
  that enforces it.

## Impact

- New: `modules/flake/shape.nix`, `modules/flake/architecture.nix`, `bin/architecture`.
- Removed: `luninet.nix` at the root.
- Changed: `modules/flake/repo-checks.nix` (escrow paths), `AGENTS.md` (layout table).
- Checks: two join the gate. No change to any machine's configuration.
