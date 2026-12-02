# host-services Specification

## Purpose

What this repository does not run. A service that moves to its own flake takes its
module, credential tree, checks, page and the workarounds it needed with it, so the
repository keeps the machine and not the service.

## Requirements

### Requirement: The repository declares no MQTT broker

The repository SHALL NOT enable, import or configure an MQTT broker, and SHALL NOT carry a
credential tree for one.

#### Scenario: No machine enables a broker

- **WHEN** every machine's evaluated configuration is inspected
- **THEN** `services.mosquitto.enable` is false
- **AND** no listener is declared
- **AND** no firewall rule exists for port 1883

#### Scenario: No broker code or credential remains

- **WHEN** the tracked tree is searched for the broker's name
- **THEN** no module, page, check, script or vars path matches
- **AND** the `microvm` flake input is absent from `flake.nix` and `flake.lock`

### Requirement: A service that leaves takes its workaround with it

The repository SHALL NOT keep a rendering workaround, a firewall rule or a test for a
service it no longer runs.

#### Scenario: The topology renders without the service

- **WHEN** the topology is evaluated
- **THEN** the machine's services contain no broker entry
- **AND** the evaluation succeeds without the `mkForce` override that existed for it
