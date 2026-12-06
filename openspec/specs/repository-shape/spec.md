# repository-shape Specification

## Purpose

What the repository's own shape means: which audience a file serves, which boundaries a
directory may not cross, and the map that is computed from those facts rather than drawn. A
layout is only a decision while something enforces it; the moment it is a paragraph, the next
file is placed by whoever is writing it.

## Requirements

### Requirement: A file whose home is undefined fails the gate

The repository SHALL fail the gate when a file sits outside the layout: unreferenced, at the
root without being an entry point, or in a domain its imports contradict.

#### Scenario: An unreferenced file

- **WHEN** a `.nix` file is tracked and no other tracked file names it or its directory
- **THEN** `checks.shape` fails and prints that path
- **AND** the failure names the rule it broke

#### Scenario: A file at the repository root that is not an entry point

- **WHEN** a `.nix` file other than `flake.nix`, `clan.nix` or `topology.nix` sits at the root
- **THEN** `checks.shape` fails and prints that path

#### Scenario: A per-system module that knows a machine

- **WHEN** a file under `modules/flake/` contains the name of a directory under `machines/`
- **THEN** `checks.shape` fails and prints the file and the machine name

#### Scenario: A domain reaching into a sibling

- **WHEN** one clan service references another service's path, or one machine references
  another machine's path
- **THEN** `checks.shape` fails and prints both paths

#### Scenario: The tree obeys every rule

- **WHEN** every rule holds
- **THEN** `checks.shape` succeeds and prints the number of files it examined
- **AND** that number is greater than zero, so a check that examined nothing cannot pass

### Requirement: The architecture map is computed from the model

The repository SHALL produce an architecture map derived from the evaluated clan inventory and
the tracked tree, and SHALL fail the gate when the map omits a domain or a machine.

#### Scenario: The map is built

- **WHEN** `nix build .#architecture` runs
- **THEN** the output holds a Mermaid graph and a JSON model
- **AND** every directory under `modules/` and every machine appears as a node
- **AND** every clan instance appears with the tags that select it

#### Scenario: The map goes blind

- **WHEN** a machine exists in `machines/` but not in the generated map
- **THEN** `checks.architecture` fails naming that machine
