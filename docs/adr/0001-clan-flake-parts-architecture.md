# ADR-0001: Clan + flake-parts, and where each kind of module belongs

**Status:** Accepted · 2026-09-17 · nixolotl

**Decision.**

1. `workstation` is both the Clan host and a managed machine (self-managed): no
   `deploy.targetHost`, updated in place with `nixos-rebuild switch --flake .#workstation`.
2. Users and SSH keys stay on Clan's inventory services (`sshd`, `users`). No hardcoded
   `openssh.authorizedKeys.keys` in a machine config.
3. `base-system` and `wsl` are real `clan.service` modules. Only `base-system` exposes a
   typed interface; `wsl` earns one when a second, differently-configured machine needs it.
   `home-manager` stays on the generic `importer` — bespoke to this flake.

**Why.** Typed per-instance settings are the point of a `clan.service`, and Clan's own
idiom. A shared baseline is exactly the thing a second machine should inherit; a build
cap or a hostname is not.

**Rejected.** `importer` + plain NixOS modules for everything: settings hardcoded per
module, low reuse, and inconsistent with clan-core. A `clan.service` wrapper for
home-manager: ceremony with no second consumer.

**Cost.** A service needs a manifest, an interface and per-instance wiring; one machine
does not amortise that, and the split above is where it stops paying.
