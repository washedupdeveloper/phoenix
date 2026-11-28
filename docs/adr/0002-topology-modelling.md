# ADR-0002: Modelling the Windows-host / WSL topology

**Status:** Accepted · 2026-10-02 · amended · nixolotl

**Decision.**

1. `topology.modules` lists the *global* topology module only. nix-topology defaults the
   machine set to every configuration that imports its NixOS module, so naming them again
   is the same information spelled twice.
2. Model the physical world: the Windows host is a `device`, the router is a `router`, and
   the guest declares `parent` and `guestType = "wsl"`.
3. The rendered diagram is a check (`checks.<system>.topology`), which is what stops (1)
   from regressing silently.

**Why.** The explicit list was both wrong (`config.nixosConfigurations` does not exist at
flake-parts' top level) and redundant, and `nix flake check` does not know the `topology`
output, so it warned and moved on.

**Rejected.** Restating `nixosConfigurations` — the spelling that broke. Binding mosquitto
to `0.0.0.0` to satisfy the renderer — service behaviour is not a rendering decision.

**Workaround, asserted.** The renderer coerces a `null` listener address; the machine
overrides `services.mosquitto.details` alone (not the whole service) with the null case
named, and `checks.unit-structure` asserts the rendered text, with measured failures for
each wrong spelling.

**Cost.** `unknown flake output 'topology'` remains: nix has no category for it.
