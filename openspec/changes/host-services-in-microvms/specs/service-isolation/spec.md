# service-isolation Specification

## ADDED Requirements

### Requirement: A service runs in a guest with its own kernel

A service declared as a microVM MUST run as a NixOS guest on a separate kernel from the
host, so that a kernel bug reached from the service is contained by the guest and not by
the host's own namespaces.

#### Scenario: The service is a virtual machine

- **WHEN** the service's unit is active and a command runs inside it
- **THEN** `systemd-detect-virt` reports `kvm` or `qemu`
- **AND** the guest's PID 1 is the guest's own, not the host's

#### Scenario: The host's process tree is not visible

- **WHEN** a command inside the guest lists `/proc`
- **THEN** it does not see a process the host started outside the guest

### Requirement: Resources are fixed at boot

The guest MUST run with the memory and vCPU count its module declares, so that a leak, a
fork bomb or an OOM inside the service reaches the guest's limit and not the host's.

#### Scenario: Memory is the declared amount

- **WHEN** the guest reports `MemTotal` from `/proc/meminfo`
- **THEN** the value is the declared `microvm.mem`, within the kernel's own overhead

#### Scenario: vCPUs are the declared count

- **WHEN** the guest runs `nproc`
- **THEN** the value is the declared `microvm.vcpu`

### Requirement: Only declared state survives a restart

A guest MUST expose persistence only through the volumes its module declares, so that a
service cannot accumulate state on the host by writing outside them.

#### Scenario: A write outside a declared volume is discarded

- **WHEN** a file is written to a path the guest's module does not declare as a volume
- **AND** the guest is restarted
- **THEN** the file is absent

#### Scenario: A write inside a declared volume survives

- **WHEN** a file is written into the declared volume
- **AND** the guest is restarted
- **THEN** the file is present

### Requirement: The service's exposure is declared

A guest MUST reach the network only through the interface and port its module declares, so
that the host's listener set remains exactly what the configuration states.

#### Scenario: The declared port answers

- **WHEN** the service is running
- **THEN** a connection to the declared port on the host succeeds

#### Scenario: No undeclared listener appears

- **WHEN** the host's listening sockets are read while the service runs
- **THEN** no port appears that the configuration does not declare
- **AND** the `e2e-ports` check continues to report only the declared set

### Requirement: A guest that cannot be built is a refusal

The host MUST fail the service's unit when its guest cannot be evaluated or built, rather
than starting the service on the host, so that a broken guest does not silently degrade
into no isolation at all.

#### Scenario: A guest that fails to build does not run on the host

- **WHEN** the guest's configuration fails to evaluate or build
- **THEN** the service's unit fails
- **AND** the service's port is not served by the host

### Requirement: The proof and the service are one configuration

The check that proves a guest MUST boot the same module the host runs, so that what the
gate verifies and what the machine starts cannot drift apart.

#### Scenario: The check imports the shipped module

- **WHEN** the service's check is evaluated
- **THEN** its guest is built from the module the host's `microvm.vms` entry names

#### Scenario: The gate runs the check

- **WHEN** `nix flake check` runs on this flake
- **THEN** the service's check is among the checks built
- **AND** a failure there fails the gate
