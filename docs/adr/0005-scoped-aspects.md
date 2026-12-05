# ADR-0005: No scope registry — a module is scoped by where it lives

**Status:** Accepted · 2026-12-03 · supersedes the scope registry built on 2026-12-02

**Decision.**

1. There is no scope registry and no resolver. A module reaches a machine because a clan
   instance lists it in `extraModules`; one `imports` instance carries every such list.
2. Scope is the directory, not a key: fleet-wide settings in
   `modules/clanServices/base-system/`, one machine's in `machines/<name>/`, a set several
   machines share in its own `modules/clanServices/<service>/` scoped by clan tags.
3. No per-machine selection inside a module. A module that must vary by machine varies in
   that machine's own file.

**Why the registry went.** Measured before deleting it: `scope.resolve` had one caller and
the registry held one key, `":::"`, so ranking, ambiguity and specificity never executed in
any machine evaluation. A 179-line library and nine tests existed to select the only entry.

**Why per-machine selection cannot come back the same way.** A module's *definitions* are
forced by the submodule type-check (`_module.freeformType`) while `config` is being
assembled, so a module that reads a machine name to choose what to emit recurses. Four
routes were measured and all fail:

| Route | Measurement |
| --- | --- |
| `config.networking.hostName` in the collector | recurses; `modules/ci-runner.nix` shows the legal contrast — a read inside an option *default* is fine, because a default is evaluated on demand |
| `lib.mkIf` guards per entry | same read, same position, same cycle |
| `_module.args.<x>` set by a sibling module | cycles too: `_module.args` is inside the same fixpoint |
| `inventory` value | `options.clan` exposes `inventory` as a config option, so it is the same cycle |

`_module.args` on the workstation carries `baseModules, diskoLib, extendModules,
extraModules, imagePkgs, moduleType, modules, noUserModules, pkgs, utils` — no machine name.
The name does exist at `config.clan.core.settings.machine.name`; it is simply unreadable from
the one position that would need it.

**What survives.** The trap above, which cost two implementation attempts and two review
rounds, and the one route that does work: an `exports` set filtered with `selectExports`,
which delivers *variants* and needs no machine identity inside the module system.

**What would re-open this.** A consumer that must choose between matching keys *and* a
machine name supplied as a `specialArgs` entry — outside the module list. Until then a
registry is machinery without a job.
