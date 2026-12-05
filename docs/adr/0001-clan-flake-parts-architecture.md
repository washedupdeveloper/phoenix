# ADR-0001: Clan + flake-parts, and where each kind of module belongs

**Status:** Accepted · 2026-09-17 · amended 2026-12-01 · nixolotl

**Decision.**

1. `workstation` is both the Clan host and a managed machine (self-managed): no
   `deploy.targetHost`, updated in place with `nixos-rebuild switch --flake .#workstation`.
2. Users and SSH keys stay on Clan's inventory services (`sshd`, `users`). No hardcoded
   `openssh.authorizedKeys.keys` in a machine config.
3. `base-system` and `wsl` are real `clan.service` modules. Only `base-system` exposes a
   typed interface; `wsl` earns one when a second, differently-configured machine needs it.
   `home-manager` stays on the generic `importer` — bespoke to this flake.
4. **A module that is not a service still has a home: an aspect.** A setting that more
   than one machine should carry, and that needs no per-instance interface, is written in
   `modules/aspects.nix` and reaches machines through the `aspects` importer instance.
   Aspects cover the case this ADR previously left to a copy-paste: shared configuration
   that is not a service. See [ADR-0004](./0004-den-and-gen.md).

**Why.** Typed per-instance settings are the point of a `clan.service`, and Clan's own
idiom. A shared baseline is exactly the thing a second machine should inherit; a build
cap or a hostname is not.

A service earns its ceremony only when it has a **typed interface a second consumer sets
differently** — that is what `settings` buys. Everything below that line is a module, and
an aspect is a module with its machine-dependence made explicit rather than hardcoded.
Three tiers, in increasing cost: machine config (one machine), aspect (2+ machines, no
interface), `clan.service` (2+ consumers, different settings each).

**Rejected.** `importer` + plain NixOS modules for **everything**: settings hardcoded per
module, low reuse, and inconsistent with clan-core. (Narrowed 2026-12-01: the objection is
to replacing services wholesale, not to the importer. Decision 4 uses the importer for
precisely the modules that do not need a service interface, and this ADR's own decision 3
already put `home-manager` there.) A `clan.service` wrapper for
home-manager: ceremony with no second consumer.

**Cost.** A service needs a manifest, an interface and per-instance wiring; one machine
does not amortise that, and the split above is where it stops paying.
