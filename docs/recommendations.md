# Recommendations

Forward-looking changes for the `phoenix` flake, in priority order: Clan.lol, flake-parts, Nix3.
Verified-and-unchanged items sit under "Considered and rejected".

## 1. Clan.lol

- **1.1 Keep `clan`, not `flake.clan`.** `flakeModules/clan.nix` makes `clan` a renamed alias of `flake.clan`
  (`mkRenamedOptionModule`), but no warning fires and clan-core's `flake.nix` and template both still write
  `clan = { ... }`, as this repo does. Matching the template beats anticipating the alias removal, and the
  migration is a one-line rename. Watch for `Obsolete option 'clan' is used` in `nix flake check`.
- **1.2 Give clanServices a `README.md` and `roles/` when a second consumer appears.** `inventory.modules`
  documents a `README.md` with `description` and `features = [ "inventory" ]` frontmatter plus one
  `roles/{role}.nix` per role; ours inline both in one `default.nix`. Not needed today (`module.input = "self"`
  resolves out of `clan.modules`), but it matters for docs/schema generation and for flake-input consumers.
- **1.3 `machine.tags` is fine as written.** The computed `filterAttrs` definition merges with the machine's
  own tags by concatenation (`types.listOf types.str`), so the explicit `[ "all" "workstation" "wsl" ]` does
  not displace the computed `nixos` tag — verified: it evals to `["all","workstation","wsl","nixos"]`.
  `inventory.tags.workstation` is equally valid and tags without editing the machine.
- **1.4 Keep `extraModules` as paths.** `service-module.nix` wraps every *string* entry in `lib.warn "String
  types for 'extraModules' will be deprecated - ${s}"` and sends paths through `lib.setDefaultModuleLocation`;
  the role option's docs still show the string form, so the docs lag the code. Do not "correct" the paths.
- **1.5 Add per-machine `description`.** `inventory.machines.<name>` also takes `description` and `icon`, both
  feeding the CLI and UI; a description per machine cheaply improves `clan machines list`.
- **1.6 Give future machines a `deploy.targetHost`.** Per ADR-0001, restated because it is the first thing
  forgotten: a remote machine needs `deploy.targetHost` (and `deploy.buildHost` if built elsewhere) before
  `clan deploy` has anything to do. `workstation` correctly has none — it is self-managed.
- **1.7 Machine templates exist; use one for the ThinkPad.**
  `clan machines create <name> --template .#bare-metal-x86`, rather than copying a machine by hand and
  forgetting the `nix-topology` import.
- **1.8 Run the clan CLI against the flake.** `clan machines list`, `clan vars list workstation`,
  `clan vars generate workstation` — the last should be a no-op on a settled machine; a diff means generators
  and committed `vars/` have drifted.
- **1.9 clan-core's `module.input` doc contradicts its resolver.** The `defaultText` says `null` means "the
  module is local", but the resolver treats `null` as clan-core (`if moduleSpec.input == null then
  { clan.modules = clanCoreModules; } else ...`); setting it to `null` on the local `base-system` fails with
  `clan-core doesn't provide clan-module with name 'base-system'`. The comment in `clan.nix` is correct —
  leave it alone.

## 2. flake-parts

- **2.1 `aarch64-linux` is closed, not pending.** `systems` is a build contract — every
  `perSystem` output must evaluate for each entry — and `x86_64-linux` is alone because it is
  the only architecture with a machine behind it. Restoring arm64:
  `docs/platform-scope.md`. Stay explicit; `inputs.systems` would bring ~11 platforms.
- **2.2 Keep `perSystem.devshells` lowercase.** devshell declares the lowercase option and maps it to
  `devShells` itself; renaming bypasses the mapping and loses `devshell.startup` and `devshell.env`.
- **2.3 One module per concern under `modules/` is the right shape.** flake-parts takes plain `imports`,
  which is what `modules/flake/*.nix` are. `flake.modules` and `partitions` are for flakes whose inputs or
  eval cost have become a problem; neither applies.
- **2.4 Use `withSystem`, not a second nixpkgs, when cross-building.** Another architecture's outputs must be
  built via `withSystem`; a `perSystem` module must not reach into another system's `pkgs`. No `pkgsFor`.
- **2.5 Expose `flake.overlays` / `flake.nixosModules` only if consumed.** Nothing consumes this flake. If
  another ever imports `phoenix` (to reuse `modules/clanServices/base-system`, say), declare them so it need
  not use `builtins.getFlake` and a store path.

## 3. Nix3

- **3.1 `nix flake check` only validates outputs it recognises.** Anything outside its fixed set of names
  prints `warning: unknown flake output '...'` and is skipped — the lesson from the topology bug, and why
  `checks.<system>.topology` exists. `clan`/`clanInternals` are clan's own; pair future outputs with a check.
- **3.2 `nix flake check --all-systems` once a second system is declared**, in CI: it exercises the `systems` list.
  With one declared platform it is the same work as the plain command.
- **3.3 Keep floating on `nixos-wsl`.** It tracks a branch and ships fixes, so a tag would stop both the
  surprises and the repairs. Floating is manual now: `nix flake update nixos-wsl` then `nh os switch`.
- **3.4 `nix fmt` is wired; add a pre-push drift hook.** treefmt provides `formatter` and `checks.treefmt`
  (named `treefmt`, not `formatting` — verified in `checks.x86_64-linux`), and the pre-commit hook runs it on
  staged files. A pre-push `nix fmt -- --fail-on-change` catches drift in files written but never staged.
- **3.5 What belongs in git.** `flake.lock` is committed — a flake without a lock is not reproducible.
  `.pre-commit-config.yaml` is ignored per the git-hooks.nix README, and `result` / `result-*` were already
  ignored. `vars/` (public halves plus encrypted secrets) and `sops/` stay tracked: clan expects both.
- **3.6 `nixConfig` carries caches and `pipe-operators`.** The caches and keys serve a third-party evaluator
  that accepts the flake config; this machine does not (`accept-flake-config` stays `false` in `base-system`)
  and sets them at system level. Accepting a flake's config is a trust decision, not a free win.
  `pipe-operators` covers imported modules but never `flake.nix` itself, which nix parses before reading
  `nixConfig`; see [`experimental-features.md`](./experimental-features.md).
- **3.7 Keep following clan-core's nixpkgs (decided).** The top-level `nixpkgs` node is a `tarball` because
  clan-core pins nixpkgs as a channel and this flake follows it — expected, not corruption. It is a floating
  pointer with no `rev`, so `nix flake update` moves it independently of clan-core (float it or
  `--override-input nixpkgs github:NixOS/nixpkgs/<rev>`), and it is `nixpkgs-unstable` rather than
  `nixos-unstable` because clan also targets darwin. Do not swap it: clan's
  `docs/src/guides/nixpkgs-flake-input/index.md` recommends following clan-core for a CI-verified
  combination, and Option 2's precondition — a package that has not landed — does not apply.
  `clan.checks.minNixpkgsVersion` would not catch a bad swap either: it only asserts `versionAtLeast "25.11"`, and this flake is on 26.11pre.

## 4. Upstream issues worth filing

- **4.1 nix-topology: document that the per-machine half is automatic.** The installation page, where a reader
  learns about `topology.modules`, never says `topology.nixosConfigurations` already defaults to every
  `nixosConfiguration` carrying a `topology` option — the gap that produced
  `topology.modules = [ config.nixosConfigurations ]`, redundant and an eval error `nix flake check` misses.

## 5. Considered and rejected

| Candidate | Why not |
| --- | --- |
| Rename `perSystem.devshells` to `devShells` | devshell maps the lowercase option into `devShells` itself; renaming loses `devshell.startup`/`devshell.env`. |
| Change `extraModules` from paths to strings | The string form is the deprecated one and warns at eval time. |
| `inputs.nix-systems` for `systems` | Pulls ~11 systems including darwin for a homelab. |
| Replace clan-core's channel-tarball nixpkgs with `github:NixOS/nixpkgs/nixos-unstable` | Clan's published guidance is to follow clan-core; see 3.7. |
| File the nix-topology mosquitto bug upstream | Fixed locally instead: the workaround is eight lines under `mkForce` and `checks.unit-structure` pins it, so an upstream fix buys a deletion rather than a capability. Reproduce it in one `nix eval` if it ever needs reporting. |
| Import `den` for aspects | Den's `nix/lib/fx.nix`, `nix/lib/schema.nix` and `nix/flake-packages.nix` call `builtins.fetchTarball`, so evaluating a Den-importing flake fetched seven `gen-*`/`nix-effects` archives from GitHub while `flake.lock` gained one node. It also sets `systems = den.systems`, re-enabling eight closed platforms, and adds a `denful` output no check verifies. The aspect idea is kept natively; see [ADR-0004](./adr/0004-den-and-gen.md). |
| Adopt Gen's `terminals.nixos` or `den.hosts` | Both generate `nixosConfigurations`, which Clan owns. A second generator is a `defined multiple times` error, not a merge. |
| Report Den's eval-time `fetchTarball` upstream | Worth knowing, not worth a report: it is how Den composes itself, not a defect it would fix. Recorded here and in ADR-0004 instead. |
| Collapse `flake-compat` | Two different upstream repositories (`NixOS/flake-compat`, `edolstra/flake-compat`), so there is nothing to follow. |
| Re-add `typos` to the pre-commit hooks | The existing block was `enable = false` with empty settings. If wanted, enable it properly and expect to build a word list. |
| Replace `nil` with `nixd` in the pre-commit hooks | git-hooks.nix ships a `nil` hook and no `nixd` hook; `nixd` is in the devshell, but a custom hook buys a lint `statix` and `deadnix` largely cover. |
