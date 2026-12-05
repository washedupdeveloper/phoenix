# Proposal: make machine-scoped aspects work, or stop claiming they do

## Why

`modules/aspects.nix` resolves an aspect per machine, and the archived change
`2026-12-02-add-scope-resolution` says one clan instance therefore "carries every
machine's variant". **Measured on 2026-12-03: it cannot.** Adding a second entry with a
machine key (`":::workstation"`) to the registry makes
`nixosConfigurations.workstation` fail with `error: infinite recursion encountered`.

The reason is not the resolver. The collector's definitions are forced while `config` is
being assembled — the submodule type-check (`_module.freeformType`) reaches them first —
so any name it needs to *choose* which module to emit is read too early. Choosing in the
body (`mkMerge`), guarding per entry (`mkIf`), and taking the name as a module argument
(`_module.args.scopeMachine`) all cycle; the last was measured and the trace is in
`docs/adr/0005-scoped-aspects.md`.

The gate never saw it because the shipped registry holds exactly one key, `":::"`, which
matches every target without reading an axis. A green gate over a registry containing only
the default case proves nothing about the parameterised path.

## What changes

The registry stays global (one process-wide default). Machine variation moves to a seam
that is evaluated where the machine name is available without touching `config`.

Three candidates, in the order this change will try them:

1. **An inventory value clan already exposes.** `inventory.machines.<name>` knows the
   machine name by construction. If a module can read that entry without going through
   `config`, the collector keyed on it is correct and needs no new concept.
2. **A specialArg threaded at the `extraModules` seam.** `clan.nix` builds the aspects
   import as a function of the machine list; if a machine's import can carry
   `{ machineName = "<name>"; }` in `specialArgs`, the collector reads an argument that is
   not part of the module fixpoint.
3. **One instance per machine variant.** Explicitly worse: it is clan's tag mechanism
   re-implemented, but it works today with `selectExports`, and it is the fallback if 1 and
   2 both cycle.

If none survives measurement, this change amends the spec to state that aspects are
global-only, and the scoped claim is struck from the record. **Implementing a seam is not
the goal; telling the truth about the seam is.**

## Out of scope

- Clan-core changes. The repository may not require an upstream patch to be correct.
- Gen/Den. ADR-0004 stands, and Den's scope engine arrives with an eval-time
  `fetchTarball`.
- Ranking and ambiguity in the resolver. Those are proven by the unit group; a machine
  axis admits only nested keys, so ambiguity is unreachable there by construction.
