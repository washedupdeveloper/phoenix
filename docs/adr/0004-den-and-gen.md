# ADR-0004: Den and Gen sit alongside Clan — as libraries, never as generators

**Status:** Accepted · 2026-12-01 · nixolotl

**Decision.**

1. `den.hosts` is never declared here. Clan owns `nixosConfigurations`.
2. A feature shared across machines becomes `den.aspects.<name>.nixos` and reaches the
   machine through its existing import list:
   `clan.machines.<name>.imports = [ (config.den.lib.aspects.resolve "nixos" config.den.aspects.<name>) ]`.
3. Den is imported the day a second machine needs a shared feature — not before.
4. Gen is not adopted.

**Why.** Measured in a throwaway flake against the `clan-core` in this lock and the den
revision fetched on 2026-12-01:

- both flake modules import into one flake-parts flake without an option collision;
- `nixosConfigurations` stayed at one entry, Clan's;
- an aspect's `networking.hostName` reached the machine through `clan.machines.<name>.imports`.

The seam closes. What is missing is a consumer: every machine-specific setting in this
repository is currently written once. An input with no consumer is a fetch, a lock entry
and a second idiom beside `clanServices`, which already says "this machine gets this
feature, in this role". Adopting a framework ahead of the need it addresses is the cost
this decision refuses, not a benefit deferred.

**Rejected.** Importing both generators — a second `flake.nixosConfigurations` is a
`defined multiple times` error, not a merge. Adopting Den now with no duplicated feature
to extract. Gen's `terminals.nixos` is the same generator collision, and its value
(module typing) overlaps merging that Clan already performs.

**Cost.** One input and one import when the first aspect appears. Den is pre-1.0 and has
broken its API before, so the resolver call is the thing to re-measure, not the decision.

**Gotchas, measured.**

- `den.lib` is a module function (`{ lib, config, inputs, ... }`), not a flake output;
  `flakeModule` must be imported before `resolve` exists.
- The flake-parts module must take `config` as an argument: `mkFlake { ... } ({ config, ... }: { ... })`.
- `den` has no `nixpkgs` input — `den.inputs.nixpkgs.follows = "nixpkgs"` only warns.
