# ADR-0004: Clan owns the generators; composition libraries are judged by criteria

**Status:** Accepted · 2026-12-01 · nixolotl · rewritten 2026-12-06

**Decision.**

1. **Clan generates.** `nixosConfigurations` comes from `inventory.machines` and
   `inventory.instances` alone. A second generator is a `defined multiple times` error,
   not a merge.
2. **A library is admitted when it clears three criteria**, and refused otherwise:
   - no network at evaluation — every input comes from our `flake.lock`;
   - no package set of its own — `systems` stays ours (`docs/platform-scope.md`);
   - no output nobody checks — the platform-scope tests reject a custom output that
     lacks a paired check.
3. **Aspects are native.** `modules/aspects.nix` holds functions from machine context to
   a NixOS module; a resolved one travels through
   `inventory.instances.<name>.roles.<role>.extraModules`, the seam the home-manager and
   topology importers already use (`clan.nix`).
4. **Gen is not adopted.** `terminals.nixos` is the same generator collision, and its
   module typing overlaps what we already run: `lib.types` enforces the record shapes the
   map depends on (`modules/flake/architecture.nix`), with no new input.

**Why Den is refused.** Measured in a throwaway flake and again here; the seam itself
composes, so the refusal rests on three costs:

1. **It fetches code outside the lock.** `builtins.fetchTarball` appears in
   `nix/lib/fx.nix:5`, `nix/lib/schema.nix:29` and `nix/flake-packages.nix:4`. Evaluating a
   Den-importing flake unpacks `gen-delivery`, `gen-dispatch`, `gen-inspect`, `gen-link`,
   `gen-view`, `gen-product` and `nix-effects` from github.com archives, while `flake.lock`
   gains exactly one node. A cold evaluation needs the network.
2. **It re-opens the platform contract.** `modules/outputs.nix:24` sets
   `systems = den.systems`, instantiating `devShells` and `checks` for eight platforms this
   repository closed on purpose. It is settable, so this is fixable — but it is a fight
   against a default, not a seam.
3. **It adds an unverified output.** `denful` has no check, which three of the
   repository's tests reject. They were right; they are why this was caught.

**Withdrawn, 2026-12-06: the blanket ban on `gen-*` libraries.** The amendment of
2026-12-02 hardened "no Den" into "importing `den` or any `gen-*` library remains refused".
That clause was broader than its evidence: the three costs are properties of Den's
framework, and the ecosystem also ships composition libraries with no framework at all.

| Library | Inputs | Network at evaluation | flake-parts seam |
| --- | --- | --- | --- |
| `den` | 11, one lock node | `fetchTarball` ×3 | none |
| `flake-aspects` | **0** — no `inputs` attribute | none; `nix/lib.nix` is plain imports | `flakeModule.nix` supplies `flake.aspects` → `flake.modules` |
| `import-tree` | **0** | none | none |

By criterion 2 those two are admissible, so they are not refused by association. Neither is
adopted: nothing in this repository yet has to be written once per class. `fish` and `ssh`
exist in both `modules/` and `modules/home/`, and two module files are cheaper than an input
until a third case appears.

**Falsifier for adoption.** Adopt `flake-aspects` when a single feature must reach both a
machine and its user and the aspect version is shorter than the equivalent pair of module
files. If it is not shorter, the criteria have been satisfied and the library is still not
worth its seam; record that measurement here.

**Rejected.** Importing both generators — a second `flake.nixosConfigurations` fails as
`defined multiple times`. Adopting Den and whitelisting `denful` plus pinning
`den.systems`: three workarounds to keep a dependency that fetches at evaluation, to obtain
a resolver `modules/aspects.nix` provides in ten lines.

**Cost.** An aspect resolved here is plain Nix, so a class-scoped aspect (Den's `nixos` and
`home-manager` keys) has no equivalent: there is one class, NixOS. When a home-manager
aspect is genuinely needed, that is the moment the falsifier fires, not before.

**Gotchas, measured.**

- Den: `den.lib` is a module function, not a flake output; `resolve` needs `config` as a
  module argument; `den` has no `nixpkgs` input to follow; options written at the top of an
  aspect are inert — without the `nixos` class key `resolve` returns an empty module and no
  error.
- Clan: an argument added to `clan.nix` must have a default, or the unit tests that import
  it standalone fail with `called without required argument`.
- Clan: a resolved aspect does not see a machine's `specialArgs`; pass what it needs.

## Amendment, 2026-12-02: re-verified at another fleet's pin

The reference fleet (sini/nix-config) is Den's author's own deployment, so its pinned
revision is the strongest test of whether the three costs are still real. At
`denful/den@2527e4d234cc4b0a85cdf8de1d60a28a00c44d5e` every call site is still present:
`nix/lib/fx.nix:5`, `nix/lib/schema.nix:29`, `nix/flake-packages.nix:4`, and
`systems = den.systems;` at `modules/outputs.nix:24`.

The `fetchTarball` calls carry a `sha256` read from a lock file *inside* Den
(`nix/lib/fx.nix` reads `../../templates/ci/flake.lock`), and `nix/flake-packages.nix`
pins a short rev in source. The content is fixed-output and reproducible when the network
is available. What breaks is narrower and still disqualifying: the hash lives outside the
consumer's `flake.lock`, and a cold evaluation is not offline-evaluable.

Gen's scope idea — specificity, and an ambiguity that is an error rather than a coin flip —
is implemented natively in `lib/scope.nix`, with the module system still doing the merging.
