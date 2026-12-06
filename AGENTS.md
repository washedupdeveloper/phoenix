# AGENTS.md

How to work in this repository. `README.md` maps `docs/`; `docs/adr/` records
decisions and the rejected alternatives. This is the part needed *before* editing.

## Verify

```bash
./bin/gate                     # the gate: builds every check (see below)
nix fmt -- --ci                # formatting only -- treefmt runs nixfmt
nix develop                    # nixd, statix, deadnix, nixfmt, clan-cli
```

`nix fmt` formats and nothing else. **statix and deadnix are pre-commit hooks, not
treefmt formatters**, so they run on commit and a green `nix fmt` says nothing about
them.

**The whole gate runs on commit.** The `gate` hook refuses a commit unless the linters,
the machine toplevel, the topology, the unit groups and the VM tests all pass. It is
guarded on `NIX_BUILD_TOP`, because `checks.pre-commit` runs the hooks again, so without
the guard the gate would call itself. Changing the hooks needs `nix develop` to reinstall them.

`./bin/gate` **builds**: `modules/flake/checks.nix` derives `flake.checks` from
`nixosConfigurations`, so every machine's toplevel is built rather than merely
evaluated. Without it, a machine that evaluates and fails to build would pass — the
one failure a config repository most needs caught.

It is also where the tests run, in three tiers from `modules/flake/tests.nix`:
`unit-<group>` (an option's value, milliseconds), `build-<group>` (the file it
rendered, seconds), `e2e-<name>` (what a running machine does, minutes, via
`pkgs.testers.runNixOSTest`). **Python is the price of the third tier and nothing
else** — an assertion that can be made against a rendered file must not boot a
machine to make it. `docs/testing.md` covers what each tier can and cannot prove,
and the two environment requirements the VM tests depend on.

## Layout

| Path | Axis | Holds |
| --- | --- | --- |
| `flake.nix` | — | inputs, `nixConfig`, the `perSystem` block |
| `clan.nix` | clan | meta, machines, inventory (services and instances) |
| `modules/flake/` | per-system | flake-parts modules: `perSystem.*` and `flake.*` |
| `modules/clanServices/` | per-machine | local clan services (`base-system`, `wsl`) |
| `modules/home/` | per-user | home-manager modules |
| `machines/<name>/` | per-machine | that machine's NixOS configuration |
| `topology.nix` | — | the physical model for nix-topology |
| `tests/` | per-system | test definitions, imported by `modules/flake/tests.nix` |

The axis is the point, and it is the whole of the scope model: a setting goes where its
audience is. Fleet-wide is `modules/clanServices/base-system/`, one machine is
`machines/<name>/`, several machines is their own `modules/clanServices/<service>/` scoped
by a clan tag. There is no registry that maps a key to a module. When several machines need
the same variant, clan's `outputs.moduleForMachine.<name>` is the seam (ADR-0005): a flake
level module keyed by machine name, resolved before the module system exists. `modules/flake/` is instantiated **once per system** and
contributes flake outputs; everything else is **per machine**. A per-machine concern
placed in `modules/flake/` would be evaluated once, for every machine at the same
time — that mistake is what this split exists to make visible.

### Enforced, not remembered

`checks.shape` fails the gate for each of these, naming the file that broke it:

| # | Rule | Why |
| --- | --- | --- |
| R1 | Only `flake.nix`, `clan.nix` and `topology.nix` sit at the root | a file at the root has no audience |
| R2 | Every `.nix` file is referenced by another one | an unreachable file is dead code the reader still pays for |
| R3 | `modules/flake/` names no machine | it is evaluated once, for every machine at the same time |
| R4 | A clan service does not reach into another | two audiences behind one import |
| R5 | One machine does not reach into another | a machine is its own boundary |
| R6 | Every `modules/home/*.nix` is imported by `modules/home/default.nix` | the user axis has one seam |

`nix build .#architecture` renders the map from the **evaluated flake**, not the tree: machines
from `nixosConfigurations`, services and their role tags from `clan.inventory`, the users each
machine declares in `home-manager.users`, and the inputs the services are built from. It writes
`result/architecture.md` as Mermaid and `result/architecture.json` for anything that wants to
query it. The same derivation is `checks.architecture`, so a map that omits a machine or a
service fails the gate; and `checks.map-eval` fails it if the generator reads a directory or
imports a file by path, which is how a map of the layout would come back.

## Invariants

Each of these is a trap that yields a plausible-looking wrong result.

- **The repository is public.** Everything in it must be safe for anyone to read: a secret
  is a sops envelope in `vars/` or `sops/`, never a value, and `checks.repo-secrets` fails
  the gate if that stops being true. The keys that open those envelopes — at
  `/var/lib/sops-nix/key.txt` and `~/.config/sops/age/keys.txt` — are out of scope by the
  owner's decision: the machine is private, and only the published tree has to be safe.
- **`nixConfig` stays literal.** Nix reads it before evaluating anything else and
  rejects a `let`-bound value with "expected a set but got a thunk". Keep each
  substituter adjacent to its key.
- **`_module.args.pkgs` must agree with `clan.pkgs`.** Two wirings of one package
  set; if they disagree, the devshell and the clan CLI disagree about `allowUnfree`.
- **`module.input = "self"` for a local clan service.** Official modules use
  `"clan-core"`. A null input resolves to clan-core, so a local service silently
  loads the wrong module.
- **The user identity is defined once**, in `modules/home/default.nix`, reaching git
  and jj through `extraSpecialArgs`. Restating it in a tool module is how the two
  copies drifted before.
- **`networking.firewall.*` is inert here.** nixos-wsl disables the firewall unit,
  so a rule documents intent and does not filter. Do not read a rule as protection,
  and do not file a port finding from config alone — check whether the unit is even
  running. This is set by the **nixos-wsl pin in `flake.lock`**, not by anything
  here, so a `nix flake update` can change it silently.
- **Services are a tag, not a list.** `user-nixolotl` and `home-manager` are assigned to
  clan's reserved `all` tag, which every machine carries automatically. Enumerating
  machines on those instances instead produces one that builds, boots, and has no account
  or no dotfiles — and nothing says so. `test_every_machine_carries_a_normal_user` and
  `test_there_is_one_home_per_machine` are what catch it.
- **The cache lists exist twice** — `flake.nix`'s `nixConfig` for other evaluators,
  `base-system`'s `nix.settings` for this machine. They need not match, but a cache
  added to one and not the other is inert on the machine that needs it.

## Conventions

- **Commit and PR text is short.** Subject <= 72 chars, no period, imperative; a PR body is
  at most What / Why / Proof, plus Risk only when merging could break something. No
  narration, no file-by-file walk of the diff. `git-writing`; `bin/commit-msg` checks it at
  commit time.

**Priority order when sources disagree:** Clan.lol → flake-parts → Nix3. Clan
governs, read from the revision pinned in `flake.lock`, not the website. A conflict
means a lower-priority source is being applied where it does not belong — not a coin
to flip.

**Inline comments** state what is not evident and would cause a mistake: a
non-obvious requirement, a workaround, or why a line is written the surprising way.
`README.md` carries the full convention, including what does not belong inline.

**No dead code.** A commented-out block is annotated with why it is kept, or deleted
— git has it.

**An ADR is deleted when its decision has left the tree, never when its action items
are done.** `docs/adr/` records the decision, the options rejected and why, and what
each one costs; the action list is the one part that finishes. While it is open, work
belongs in `recommendations.md`.

## Specs (OpenSpec)

A behavior change starts in `openspec/changes/<name>/` (proposal, spec delta, tasks), not in
code. `openspec list --specs` before proposing; `openspec validate <name> --strict` before
applying and before archive; `openspec archive <name> --yes` when the work lands.
Procedure: the `openspec` skill. Pure refactors and dependency bumps set `skip_specs: true`.

The CLI comes from the flake — `nix run .#openspec -- <command>` — so the version is the one
in `flake.lock` and nothing is installed into a profile.

**Spec first, test second, both before the code.** A change states what the system must
do as requirements with scenarios; each scenario becomes a test whose name states it; each
task names the command that proves it. A requirement without a test is a wish, and a task
without an evidence command is unproven. The loop is written out in the council
repository's `docs/sdd.md` and applies here unchanged.

**Done means archived.** A change with every task ticked is finished; archive it in the same
commit as the last task. The `openspec` CI job fails on a finished change that is still open,
so an unarchived change is a red gate rather than a loose end.

The same rule governs how work is reported:

- A **decision** is a row in the change's `design.md`: the option taken, the options
  rejected, and what would falsify the choice.
- A **verdict** on the work is a row in `tasks.md`: the claim, the command that settles it,
  and the result. "Done" without an evidence command is unproven.
- A **presentation** to the owner is rendered from the change, not restated in chat. Chat
  carries the decision table and a pointer to the artifact.
