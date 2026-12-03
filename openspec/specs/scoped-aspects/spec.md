# scoped-aspects Specification

## Purpose

State that an aspect registry entry applies to every machine, and refuse a machine-scoped
key by name rather than delivering it: the collector cannot read the machine name before
`config` exists (ADR-0005).

## Requirements

### Requirement: An aspect delivered to a machine is global-only

An aspect registry entry SHALL be global. A key that fills the machine axis SHALL be
refused at evaluation with a message naming the key, because the collector's definitions are
forced before `config` exists and the machine name is only reachable through `config`
(ADR-0005). Delivering a per-machine aspect is unimplemented; a named refusal is preferred
to an infinite recursion discovered in a machine evaluation.

#### Scenario: A machine-scoped key is refused by name

- **WHEN** the registry holds a key that fills the machine axis
- **THEN** evaluating the aspects module throws a message naming that key and ADR-0005
- **AND** `nix build .#checks.x86_64-linux.aspects` asserts the refusal

#### Scenario: A global registry is accepted

- **WHEN** every key leaves the machine axis empty
- **THEN** the module evaluates and the collector delivers the resolved modules
- **AND** the machine it is evaluated for receives them

#### Scenario: A machine variant is a second instance

- **WHEN** a machine needs configuration no other machine should receive
- **THEN** it is delivered by a second clan instance filtered with `selectExports`
- **AND** not by a key in this registry
