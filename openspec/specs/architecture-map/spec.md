# architecture-map Specification

## Purpose

How the pieces fit together, read from the evaluation rather than from the tree: the inputs
a service is built from, the clan instances that exist, the machines they select by tag, and
the users each machine declares. It answers "what does this configuration do", and works on
any flake, because nothing in it is derived from where a file happens to sit.

## Requirements

### Requirement: The map is derived from the evaluation alone

The generator MUST NOT discover anything by reading the repository's directory structure.

#### Scenario: A directory read would change the picture

- **WHEN** the generator source is inspected
- **THEN** it contains no `readDir` over a repository directory and no import of a
  repository file path
- **AND** `checks.map-eval` fails naming any that appear

#### Scenario: A machine that exists only in the evaluation

- **WHEN** `nixosConfigurations` gains a machine
- **THEN** the map gains that node without any other change

### Requirement: Every entity the evaluation knows appears

The map MUST contain each machine, each clan instance, each home-manager user, and each
flake input.

#### Scenario: An entity is missing

- **WHEN** an instance is in `clan.inventory.instances` but not in the map
- **THEN** `checks.architecture` fails naming it

### Requirement: Edges are recomputable

Each edge MUST correspond to a relation present in the evaluation, not to a layout choice.

#### Scenario: Tag membership

- **WHEN** an instance's role tags select a machine
- **THEN** the map draws that edge
- **AND** an independent recomputation from `clan.inventory` produces the same pairs
