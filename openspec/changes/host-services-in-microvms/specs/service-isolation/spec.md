# service-isolation Specification

## ADDED Requirements

### Requirement: A service answers only while its guest is up

A service declared as a microVM MUST be served by its guest and by nothing else, so that a
guest which fails to start is an outage and never a silent fallback to running the service
on the host.

#### Scenario: The host does not run a copy of the service

- **WHEN** the guest is configured and the host has been rebuilt
- **THEN** the service's own systemd unit does not exist on the host
- **AND** the host has no process of it

#### Scenario: The declared port answers while the guest is up

- **WHEN** the guest's unit is active and its service has finished booting
- **THEN** a publish through the declared host port completes

#### Scenario: Stopping the guest closes the port

- **WHEN** the guest's unit is stopped
- **THEN** the declared host port no longer accepts a connection

### Requirement: Resources are fixed at boot

The guest MUST be started with the memory and vCPU count its envelope declares, so that a
leak, a fork bomb or an OOM inside the service reaches the guest's limit rather than the
host's.

#### Scenario: The hypervisor carries the declared memory

- **WHEN** the guest is running and the command line of its qemu process is read from the host
- **THEN** the memory argument is the declared `microvm.mem`

#### Scenario: The hypervisor carries the declared vCPUs

- **WHEN** the same command line is read
- **THEN** the CPU argument is the declared `microvm.vcpu`

### Requirement: Only declared state survives

A guest MUST expose persistence through the volumes its envelope declares and no other
path, so that the service cannot accumulate state on the host by writing outside them.

#### Scenario: Exactly one volume is declared, at the service's data directory

- **WHEN** the guest's evaluated configuration is inspected
- **THEN** `microvm.volumes` has one entry
- **AND** its mount point is the service's data directory

#### Scenario: The volume receives the broker's writes

- **WHEN** the guest is running and has accepted a publish
- **THEN** its data directory is the declared volume, not the guest's ephemeral root

#### Scenario: Retention across a stop is not claimed

- **WHEN** the guest stops without the broker receiving a shutdown signal
- **THEN** no requirement is made about retained messages, because mosquitto flushes on
  SIGTERM and a microVM stop does not deliver one

### Requirement: The exposure is declared

A guest MUST reach the network only through the interfaces and forwards its envelope
declares, so that the host's listener set gains exactly what the configuration states.

#### Scenario: The declared forward is the only one

- **WHEN** the guest's evaluated configuration is inspected
- **THEN** `microvm.forwardPorts` has one entry
- **AND** it maps the declared host port to the service's port

#### Scenario: The guest admits the declared port

- **WHEN** the guest's own firewall is evaluated
- **THEN** it admits the port the declared forward targets, because qemu's user-mode network
  arrives as an ordinary packet on the guest's interface

#### Scenario: No interface beyond the declared one

- **WHEN** the same configuration is inspected
- **THEN** `microvm.interfaces` has one entry
- **AND** its type is one that needs no host tap or bridge

### Requirement: The credential is read from a runtime path

The service's password hash MUST be delivered from the host at boot and MUST NOT be baked
into the guest's closure, so that a rebuild does not copy the credential into the world
readable nix store.

#### Scenario: The hash path is not a store path

- **WHEN** the guest's evaluated configuration is inspected
- **THEN** the broker's password-hash path begins with `/run/`
- **AND** it does not begin with `/nix/store/`

### Requirement: The proof and the service are one configuration

The check that proves a guest MUST boot the module the host declares, so that what the gate
verifies and what the machine starts cannot drift apart.

#### Scenario: The check imports the shipped module

- **WHEN** the service's check is evaluated
- **THEN** its guest is built from the same module path the machine's `microvm.vms` entry names

#### Scenario: The gate runs the check

- **WHEN** `nix flake check` runs on this flake
- **THEN** the service's check is among the checks built
- **AND** a failure there fails the gate
