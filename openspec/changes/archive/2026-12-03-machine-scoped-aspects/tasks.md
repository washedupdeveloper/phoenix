# Tasks

Each task names the command that proves it. The repo gate is `nix flake check --keep-going`.

## 1. Measure the seam, do not argue it

- [x] 1.1 No module argument carries the machine name.
      Prove: `nix eval --impure --json --expr 'builtins.attrNames (…nixosConfigurations.workstation._module.args)'`
      → `baseModules, diskoLib, extendModules, extraModules, imagePkgs, moduleType, modules, noUserModules, pkgs, utils`
- [x] 1.2 The machine name exists in config, so the block is position not absence.
      Prove: `…config.clan.core.settings.machine.name` → `"workstation"`
- [x] 1.3 The inventory is a config option, not a value outside the fixpoint.
      Prove: `…options.clan` → `core, deployment, inventory, meta, networking`
- [x] 1.4 `selectExports` delivers variants over an already-built registry.
      Prove: `grep -n 'selectExports' <clan-core>/lib/exports/exports.nix` → `filterAttrsByName (scopeKey: pred (parseScope scopeKey))`

## 2. Enforce the limitation instead of describing it

- [x] 2.1 A machine-scoped key is refused with a message naming the key and ADR-0005.
      Prove: a `":::workstation"` entry in the registry evaluates to
      `aspects: a machine-scoped key is not supported (:::workstation)`
- [x] 2.2 The refusal is a pure function the suite can assert.
      Prove: `nix build .#checks.x86_64-linux.aspects`
- [x] 2.3 A global registry still evaluates and delivers.
      Prove: `nix eval … (import …/modules/aspects.nix).registry` → `collectorFor, machineScopedKeys, registry`

## 3. Record it where the next reader looks

- [x] 3.1 The spec states global-only with a scenario per branch.
      Prove: `nix run .#openspec -- validate --specs --strict`
- [x] 3.2 ADR-0005 carries the three measurements and what would re-open the decision.
      Prove: `grep -n 'the three candidate seams, measured' docs/adr/0005-scoped-aspects.md`
- [x] 3.3 The module header no longer claims one instance carries every machine's variant.
      Prove: `grep -c 'carries every' modules/aspects.nix` → 0

## Evidence

| Claim | Command | Result |
| --- | --- | --- |
| No machine name in module args | `nix eval … builtins.attrNames …_module.args` | 10 args, none equal `workstation` |
| The name is in config | `…config.clan.core.settings.machine.name` | `workstation` |
| Inventory is a config option | `…options.clan` | `core, deployment, inventory, meta, networking` |
| A machine key is refused | planted `":::workstation"`, then evaluate the module | `aspects: a machine-scoped key is not supported (:::workstation)` |
| The refusal is proven by the gate | `nix build .#checks.x86_64-linux.aspects` | builds |
| A global registry evaluates | `nix eval … .registry` | `collectorFor, machineScopedKeys, registry` |
