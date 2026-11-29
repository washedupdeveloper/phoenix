# VM Sandbox

## ADDED Requirements

### Requirement: A command runs in a separate kernel

A sandboxed command SHALL run inside a NixOS guest booted by `runNixOSTest`, never on
the host and never in a namespace of the host kernel.

#### Scenario: The guest is a virtual machine

- **WHEN** a command runs in the sandbox and reports `systemd-detect-virt`
- **THEN** the answer is `kvm` or `qemu`, never `none`

#### Scenario: The host process tree is not visible

- **WHEN** a command lists `/proc` in the guest
- **THEN** no host process appears, because PID 1 is the guest's init

### Requirement: The guest has no path off the machine

The guest SHALL boot with no default route and no resolver, and SHALL NOT reach the
internet, so a command cannot exfiltrate or fetch even if it opens a socket.

#### Scenario: An outbound connection fails

- **WHEN** a command connects to `1.1.1.1:443` in the guest
- **THEN** the connection is refused or times out
- **AND** `/proc/net/route` contains no default route
- **AND** name resolution fails

#### Scenario: Every remaining interface is inert

- **WHEN** the guest lists its interfaces
- **THEN** any interface other than `lo` carries no address and no route

### Requirement: The host filesystem is not shared

The guest SHALL mount no persistent host path except the read-only nix store, and SHALL
NOT be able to change anything the host keeps.

#### Scenario: Host paths are absent

- **WHEN** a command looks for `/mnt`, the invoking user's home, or the host's
  credential store
- **THEN** none of them exists in the guest

#### Scenario: The store is read-only

- **WHEN** a command attempts to create a file in `/nix/store`
- **THEN** the write fails
- **AND** the store is mounted read-only over a virtiofs lower layer

#### Scenario: The driver's sharing channels do not persist

- **WHEN** a command writes through the driver's virtiofs shares (`/tmp/shared`,
  `/tmp/xchg`)
- **THEN** the write lands in the run's own temporary build state
- **AND** nothing survives the run, because that state is discarded with it

Measured, not assumed: both shares are mounted `rw` and a write succeeds. They are the
test driver's transfer mechanism, backed by the build's temporary directory — not a host
path the user keeps. The requirement is that nothing persists, not that the channel is
absent.

### Requirement: Resources are bounded at boot

The guest SHALL boot with a fixed memory size and core count, so a command cannot
exhaust the host's memory or CPU.

#### Scenario: A fork bomb is bounded

- **WHEN** a command spawns processes without limit
- **THEN** the guest's memory limit holds and the host remains responsive

### Requirement: Nothing survives the command

The guest SHALL be discarded when the command ends; no guest filesystem, process or
mount SHALL persist on the host.

#### Scenario: A second run sees a clean guest

- **WHEN** a command creates a file and a second command runs
- **THEN** the file is absent from the second run
- **AND** no qemu process survives the first

### Requirement: Test and runner share one configuration

The e2e test and the runnable sandbox SHALL be built from the same NixOS module, so a
test cannot pass against a configuration the runner does not use.

#### Scenario: The test boots what the runner boots

- **WHEN** the sandbox module changes
- **THEN** both the `sandbox-vm` app and the `sandbox-vm-isolation` check change with it

### Requirement: A VM that cannot boot is a refusal

The sandbox SHALL refuse to run the command when it cannot boot a guest, rather than
falling back to the host or to the namespace sandbox.

#### Scenario: No usable virtualisation

- **WHEN** the guest cannot be booted
- **THEN** the sandbox exits non-zero, naming the reason
- **AND** the command is not executed on the host
