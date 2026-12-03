# scope-resolution Specification

## Purpose

Resolve a clan scope key to the single closest entry, and refuse a match that is
ambiguous or absent. Specificity is the set of axes an entry constrains, compared by
strict inclusion; a key that constrains a different axis is incomparable, not weaker.

## Requirements

### Requirement: A scope resolves to the single most specific entry

A resolver SHALL choose, among the entries whose scope matches a target, the entry that
constrains the most fields, and SHALL refuse the resolution when two or more entries are
equally specific and not the same key.

#### Scenario: The closer scope wins

- **WHEN** a global entry (`:::`) and a machine entry (`:::workstation`) both match the
  target machine `workstation`
- **THEN** the machine entry is returned

#### Scenario: An incomparable pair is refused

- **WHEN** two entries constrain the same number of different fields and both match
- **THEN** the resolver throws a message naming both keys
- **AND** it does not pick one by attribute order

#### Scenario: Nothing matching is refused

- **WHEN** no entry matches the target
- **THEN** the resolver throws a message naming the target

#### Scenario: An empty field is a wildcard

- **WHEN** an entry leaves a field empty
- **THEN** that field does not constrain the match
- **AND** the entry's rank counts only the fields it fills

### Requirement: Resolution is demand-driven

The resolver SHALL NOT evaluate the value of an entry it does not choose.

#### Scenario: A losing entry that throws is never forced

- **WHEN** a wildcard entry's value is `throw "…"` and a closer entry wins
- **THEN** resolution returns the closer value
- **AND** the throwing value is never evaluated

### Requirement: An aspect is selected per machine through one instance

The aspect registry SHALL resolve, for each aspect, the most specific entry matching the
machine being evaluated, and SHALL deliver the result as a module through clan's existing
`extraModules` seam.

#### Scenario: A global aspect reaches every machine

- **WHEN** an aspect has one entry at `:::`
- **THEN** every machine's evaluated configuration carries its settings

#### Scenario: A machine entry overrides only that machine

- **WHEN** the same aspect also has an entry at `:::workstation`
- **THEN** `workstation` gets the machine entry
- **AND** another machine would get the global entry

#### Scenario: The seam is clan's, not a new one

- **WHEN** the registry is wired
- **THEN** `clan.nix` keeps one `importer` instance and `extraModules` is its only
  delivery mechanism
- **AND** no change to clan-core is required

### Requirement: A null target axis is refused

A resolver SHALL refuse a `null` target axis when that axis is read. Matching
short-circuits on the axes a key leaves empty, so an axis that no entry fills is never
read, and a wildcard-only registry answers the target with its entry. Refusing eagerly is
not available: the caller builds the target from `config.networking.hostName`, and forcing
that while a module's definitions are collected recurses (ADR-0005).

#### Scenario: A null axis is an error when an entry fills that axis

- **WHEN** a target is `{ machine = null; }` and some entry fills the machine axis
- **THEN** resolution throws a message naming the axis
- **AND** it does not return the entry, and does not report "no entry matches"

#### Scenario: A wildcard-only registry answers a null axis

- **WHEN** every entry leaves the machine axis empty and the target is `{ machine = null; }`
- **THEN** resolution returns the closest entry rather than throwing
- **AND** `test_a_wildcard_only_registry_answers_a_null_target` asserts it
