# Design

## D1. Read the flake, not the repository

Every node is an attribute of the evaluated flake: `nixosConfigurations.*`,
`clan.inventory.*`, `config.home-manager.users.*`, `inputs.*`. A flake without clan still
produces a map (inputs + machines); a flake without home-manager still does. Nothing is
discovered by walking directories, so the same generator works on any flake.

Rejected: option-definition walking for file attribution. Measured twice: `boot.uki` and
`services.soundmodem` throw during evaluation, and `builtins.tryEval` does not catch them,
so one bad default takes the entire map down.

## D2. Edges are membership

An edge is a real relation the evaluation already decided: an instance's role tags select
machines, and a machine's `home-manager.users` names its users. Nothing is inferred from
placement.

## Falsifiers

- D1 fails if the generator needs a path that exists only in this repository.
- D2 fails if an edge cannot be recomputed independently from the inventory.
