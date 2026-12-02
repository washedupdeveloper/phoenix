# Tasks

Each task names the command that proves it. `nix flake check --keep-going` is the repo gate.

## 1. The library

- [x] 1.1 `lib/scope.nix` parses a four-part key, reports the axes it constrains, and
      matches it against a target with empty fields as wildcards.
      Prove: `nix build .#checks.x86_64-linux.scope`
- [x] 1.2 A closer scope wins, and a wildcard loses to a constrained axis.
      Prove: `test_the_closer_scope_wins`, `test_a_wildcard_matches_any_value`,
      `test_a_machine_entry_does_not_match_another_machine`.
- [x] 1.3 Two incomparable scopes are refused — including the pair whose counts *differ*,
      which is the case a ranking by count gets wrong.
      Prove: `test_an_incomparable_pair_is_refused`,
      `test_cardinality_is_not_specificity`, `test_the_cardinality_pair_is_both_maximal`.
- [x] 1.4 No match is refused, naming the target.
      Prove: `test_no_match_is_refused`.
- [x] 1.5 Resolution does not force an entry it does not choose.
      Prove: `test_resolution_does_not_force_the_entry_it_does_not_choose`.
- [x] 1.6 A nested scope on the full four-axis target resolves to the point.
      Prove: `test_a_nested_scope_wins_on_the_full_target`.

## 2. The consumer

- [x] 2.1 `modules/aspects.nix` is a registry keyed by scope and returns a collector module;
      `clan.nix` is unchanged.
      Prove: `git diff --stat clan.nix` is empty, and the machine evaluates.
- [x] 2.2 The housekeeping aspect still reaches the machine through the registry.
      Prove: `test_every_machine_gets_the_housekeeping_aspect`;
      `nix eval --json …config --apply 'c: { nh = c.programs.nh.enable; gc = c.nix.gc.automatic; }'`
      is `{"gc":false,"nh":true}`.
- [x] 2.3 The hardcoded checkout path is gone from the tree.
      Prove: `git grep -l '/home/nixolotl/projects/phoenix'` lists only this change's record.
- [x] 2.4 Every aspect has a global entry, so none silently applies to nothing.
      Prove: `test_the_registry_has_a_global_entry_for_every_aspect`.

## 3. The record

- [x] 3.1 `docs/adr/0004` carries the re-verification, the corrected reproducibility claim
      and this decision.
      Prove: `grep -n 'Amendment, 2026-12-02' docs/adr/0004-den-and-gen.md`.
- [x] 3.2 `AGENTS.md` names the new axis.
      Prove: `grep -n 'lib/' AGENTS.md`.

## 4. Gate

- [x] 4.1 Everything green.
      Prove: `nix flake check --keep-going` → `GATE_EXIT=0`, `all checks passed!`
- [x] 4.2 Formatting and hooks clean.
      Prove: `nix fmt -- --ci`; `nix build .#checks.x86_64-linux.pre-commit`.

## Evidence

Measured on this machine, 2026-12-02.

| Claim | Command | Result |
| --- | --- | --- |
| the closer scope wins | `nix eval --file probe.nix` | `"closer": "specific"` |
| a wildcard matches anything | same | `"wildcard_matches": true` |
| another machine does not match | same | `"other_machine_matches": false` |
| equal-count incomparables are refused | same | `"ambiguous_threw": true` |
| **different-count** incomparables are refused | same | `"cardinality_threw": true` |
| a nested scope wins on the full target | same | `"nested_wins": "point"`, `"unique_max": 1` |
| no match is refused | same | `"no_match_threw": true` |
| a losing entry is not forced | same | `"lazy": "ok"` (its value is `throw`) |
| the count is not the order | same | `"ranks": [0,1,2,1,4]` — kept as display only |
| the aspect reaches the machine | `nix eval …config` | `{"gc":false,"nh":true,"nixld":true}` |
| the group builds | `nix build .#checks.x86_64-linux.scope` | exit 0 |
| the suite is live, not merely green | mutate one `expected`, rebuild | `1 tests failed: [{"expected":"WRONG-ON-PURPOSE","name":"test_the_closer_scope_wins","result":"specific"}]`, exit 1; restored → exit 0 |
| `clan.nix` untouched | `git diff --stat clan.nix` | empty |
| the gate | `nix flake check --keep-going` | `GATE_EXIT=0`, `all checks passed!`, 30 checks |
| hooks | `nix build .#checks.x86_64-linux.pre-commit` | 12 hooks Passed |

## Out of scope

- An exports consumer: this repository declares none.
- The performance work (D6), with the falsifier stated there.
- Multi-class aspects (ADR-0004 leaves that for the second platform).
