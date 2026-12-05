# A scope resolver, and scope-aware aspects

## Why

Clan's export system keys everything by a four-part scope, `service:instance:role:machine`.
It can filter (`selectExports` takes a predicate) and it can look up an exact key
(`getExport`). What it cannot do is **decide**: when two exports match, nothing orders
them, and when two *incomparable* scopes both match, nothing notices. A caller either
takes whatever the attribute order gives it or merges blindly.

That gap is the substance of the gist (`sini/23a94fc1`, "Gen ecosystem integration
opportunities for Clan-core", 2026-05-27): Neron's `D < I < P` specificity would let a
closer scope shadow a farther one deterministically, and an ambiguity would become an
error rather than a coin flip. The same gist proposes gen-scope, gen-select, gen-schema,
gen-derive and gen-bind as the machinery.

This change takes the part that pays at this repository's scale and refuses the rest, with
reasons recorded per library in `design.md`. Concretely: a ~90-line pure library that
ranks clan keys by specificity and refuses a tie, and one real consumer — the aspect
registry, so a machine-specific variant of an aspect needs no second clan instance.
Den and Gen are not imported. ADR-0004's three measured costs were re-verified against the
den revision the reference fleet pins, and still hold to the line number.

## What changes

- `lib/scope.nix` — `split`, `join`, `rank`, `matches`, `candidates`, `resolve`. Pure
  functions over strings and attrsets; no clan internals, no new input.
- `modules/aspects.nix` — aspects become a registry keyed by scope
  (`aspect name -> scope key -> context -> module`), and the module contributes a
  `collectorFor` that resolves the most specific entry per machine.
- `flake.nix` — the `aspects` argument becomes the collector, built with `self.outPath`
  instead of a hardcoded checkout path.
- `modules/flake/tests.nix` / `tests/unit/default.nix` — a `scope` group: specificity,
  ambiguity, wildcards, no-match, demand-driven resolution, and the wired aspect.
- `docs/adr/0004` — an amendment recording the re-verification and this decision.

## Non-goals

- **Not a Den or Gen import.** No new flake input. The reasons are ADR-0004, re-measured.
- **Not a scope *graph*.** No import edges, no cycle detection, no transitivity. Clan has
  no export-consumer in this repository to exercise them, and a graph with one edge is a
  drawing, not a mechanism.
- **Not a performance change.** The gist's `O(tags × machines)` analysis is about a
  four-host, thirty-service fleet. This machine has one machine and eight instances.
- **Not multi-class aspects.** One class (NixOS), as ADR-0004 decided.
- **Not an exports consumer.** The resolver is tested against exported keys; phoenix
  declares no exports yet, so nothing is wired to them.
