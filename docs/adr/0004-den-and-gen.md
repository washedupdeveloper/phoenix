# ADR-0004: Den and Gen sit alongside Clan — as libraries, never as generators

**Status:** Accepted · 2026-12-01 · nixolotl

**Decision.**

1. Den is not imported. `den.hosts` is never declared: Clan owns `nixosConfigurations`.
2. Aspects are native. `modules/aspects.nix` holds functions from machine context to a
   NixOS module; a resolved one travels through Clan's existing
   `inventory.instances.<name>.roles.<role>.extraModules` — the same seam the
   home-manager and topology importers already use (`clan.nix`).
3. Gen is not adopted. Its `terminals.nixos` is the same generator collision, and its
   module typing overlaps merging Clan already performs.

**Why not Den.** The seam composes — measured in a throwaway flake and again here: both
flake modules import without an option collision, `nixosConfigurations` stays at one
entry, and an aspect's config reaches the machine. It is rejected on three measured
costs, not on taste:

1. **It fetches code outside the lock.** `builtins.fetchTarball` appears in den's
   `nix/lib/fx.nix:5`, `nix/lib/schema.nix:29` and `nix/flake-packages.nix:4`.
   Evaluating a Den-importing flake unpacks `gen-delivery`, `gen-dispatch`,
   `gen-inspect`, `gen-link`, `gen-view`, `gen-product` and `nix-effects` from
   github.com archives. `flake.lock` gained exactly one node. A locked flake whose
   evaluation reaches the network is not reproducible, and in this repository
   reproducibility is the premise.
2. **It re-opens the platform contract.** Den's `modules/outputs.nix:26` sets
   `systems = den.systems`; importing the module made `devShells` and `checks`
   instantiate for `aarch64-darwin`, `aarch64-linux`, `armv6l-linux`, `armv7l-linux`,
   `i686-linux`, `powerpc64le-linux`, `riscv64-linux` and `x86_64-freebsd`. This
   repository closed those on purpose (`docs/platform-scope.md`). `den.systems` is
   settable, so this is fixable — but it is a fight against a default, not a seam.
3. **It adds a flake output.** `denful` becomes a custom output with no check, which
   three of the repository's own tests reject (`test_the_only_custom_output_is_the_topology`,
   `test_every_custom_output_is_paired_with_a_check`, and the systems assertion). They
   were right; they are the reason this was caught.

**Rejected.** Importing both generators — a second `flake.nixosConfigurations` is a
`defined multiple times` error, not a merge. Adopting Den and whitelisting `denful`
plus pinning `den.systems`: three workarounds to keep a dependency that fetches at eval
time, to obtain a resolver this file already provides in ten lines.

**Cost.** An aspect resolved here is plain Nix, so a class-scoped aspect (Den's `nixos`
key) has no equivalent — there is one class, NixOS. When a home-manager aspect is
genuinely needed, that is the moment to revisit, not before.

**Gotchas, measured.**

- Den: `den.lib` is a module function, not a flake output; `resolve` needs `config` as a
  module argument; `den` has no `nixpkgs` input to follow; options written at the top of
  an aspect are inert — without the `nixos` class key `resolve` returns an empty module
  and no error.
- Clan: an argument added to `clan.nix` must have a default, or the unit tests that
  import it standalone fail with `called without required argument`.
- Clan: a resolved aspect does not see a machine's `specialArgs`; pass what it needs.
