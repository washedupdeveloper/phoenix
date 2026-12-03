# scoped-aspects

## ADDED Requirements

### Requirement: A machine-scoped entry is delivered, or the seam says it cannot be

An aspect registry entry whose key fills the machine axis SHALL apply to that machine, and
SHALL dominate the global entry when both match. If no seam can deliver it without an
evaluation cycle, the specification SHALL state that aspects are global-only rather than
leaving the capability implied.

#### Scenario: A machine-scoped entry lands

- **WHEN** the registry holds `":::"` and `":::workstation"`, and
  `nixosConfigurations.workstation` is evaluated
- **THEN** the module from `":::workstation"` is in the configuration
- **AND** the closer entry dominates the global one, so no duplicate application occurs
- **AND** `nix build .#checks.x86_64-linux.scoped-aspects` proves it

#### Scenario: Another machine does not receive it

- **WHEN** the same registry is evaluated for a machine whose name is not `workstation`
- **THEN** the `":::workstation"` module is absent
- **AND** the global entry applies instead

#### Scenario: The limitation is stated when it stands

- **WHEN** no seam delivers a machine-scoped entry
- **THEN** this spec and `scope-resolution` state that aspects are global-only
- **AND** ADR-0005 carries the measurement that established it
