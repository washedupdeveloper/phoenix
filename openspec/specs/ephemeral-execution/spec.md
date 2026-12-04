# ephemeral-execution Specification

## Purpose

A command runs in a place that shares almost nothing with the host, and leaves nothing
behind when it ends. This is a cleanliness guarantee first: a program that writes to its
home, its temp directory or the store writes into memory the kernel frees. Isolation is
what makes the cleanliness checkable -- with the filesystem, the process tree and the
network unshared, there is no route by which a write reaches the host.

## Requirements

### Requirement: A command runs in its own namespaces

The sandbox SHALL run the command in private mount, PID, IPC, UTS, cgroup and user
namespaces, so that it sees only its own process tree and cannot signal, trace or reach a
process outside it.

#### Scenario: The process tree is private

- **WHEN** a command lists `/proc` inside the sandbox
- **THEN** it sees only itself and the processes it started
- **AND** it cannot see a process that was already running on the host

#### Scenario: The hostname does not leak

- **WHEN** a command reads `/proc/sys/kernel/hostname` inside the sandbox
- **THEN** the value is not the host's hostname

### Requirement: The host is read-only

The sandbox SHALL mount the system read-only and SHALL provide a single writable scratch
directory, so a command cannot create, modify or delete anything the host persists.

#### Scenario: A write outside scratch fails

- **WHEN** a command writes to `/`, `/etc`, `/nix/store` or the user's home
- **THEN** the write fails and the host file is unchanged

#### Scenario: A write inside scratch succeeds and vanishes

- **WHEN** a command writes a file into its scratch directory and exits successfully
- **THEN** the host has no file at that path afterwards

#### Scenario: A signal does not leave debris

- **WHEN** a command is killed by the sandbox's timeout
- **THEN** the host has no file it created, and no process of it survives

### Requirement: The network is unavailable unless shared

The sandbox SHALL run with no network interface other than loopback, and SHALL grant a
shared network only when the caller asks for it.

#### Scenario: A command cannot reach the network by default

- **WHEN** a command attempts an outbound connection inside the sandbox
- **THEN** the attempt fails
- **AND** no interface other than loopback exists

#### Scenario: Sharing the network is explicit

- **WHEN** the caller passes the network opt-in
- **THEN** the command can reach the network
- **AND** the sandbox announces on stderr that the network was shared

### Requirement: Credentials beside the work are not readable

The sandbox SHALL mask the user's home, `/root` and the Windows mount, and SHALL bind back
only the directory the caller named as the work tree.

#### Scenario: The credential store is absent

- **WHEN** a command inside the sandbox reads the Hermes credential store or a path under
  the user's home outside the work tree
- **THEN** the path does not exist

#### Scenario: The work tree stays readable

- **WHEN** the caller names a work tree under a masked directory
- **THEN** the work tree's own files are readable inside the sandbox

### Requirement: Provisioned dependencies are available

The sandbox SHALL run with a `PATH` assembled from the store paths the host resolved for
the caller's declared packages and devshell, and SHALL NOT require the network to reach
them.

#### Scenario: A declared package resolves inside

- **WHEN** the caller declares a package and the command runs a binary from it
- **THEN** the binary runs inside the sandbox with no network

#### Scenario: An undeclared binary is not on PATH

- **WHEN** the caller declares no packages and the command names a store binary that is not
  a shell builtin
- **THEN** the command fails with "not found"

### Requirement: A missing bubblewrap is a refusal

The sandbox SHALL refuse to run when bubblewrap is not available, rather than running the
command unconfined.

#### Scenario: No bubblewrap on PATH

- **WHEN** bubblewrap cannot be found
- **THEN** the tool exits non-zero with a message naming bubblewrap
- **AND** the command is not executed

### Requirement: Nothing survives a run

The sandbox SHALL redirect `HOME`, `TMPDIR` and the working directory into storage the
kernel frees when the last process exits, so a command that writes to its home directory
or to temporary storage cannot leave a file on the host.

#### Scenario: A write to the home directory does not reach the host

- **WHEN** a command writes a file into `$HOME` inside the sandbox
- **THEN** the sandbox's `$HOME` is its own temporary directory, not the caller's
- **AND** the caller's home directory is unchanged afterwards

#### Scenario: A write to temporary storage does not reach the host

- **WHEN** a command writes a file into `$TMPDIR` or `/tmp` inside the sandbox
- **THEN** the host has no file at that path afterwards

#### Scenario: The caller's home is the control, not an assumption

- **WHEN** the check points `HOME` at a real directory containing a control file
- **THEN** the control file is unchanged after the run
- **AND** the check fails if the masking stops working, rather than passing on a no-op

### Requirement: The project's devshell is available

The sandbox SHALL be able to put a flake's development shell on `PATH`, resolved before
the sandbox starts, and SHALL admit only nix store paths into that `PATH`.

#### Scenario: A devshell tool is available inside the sandbox

- **WHEN** the caller asks for the current directory's devshell and runs a tool it provides
- **THEN** the tool resolves to a path in the nix store

#### Scenario: The caller's ambient PATH does not leak in

- **WHEN** the devshell is resolved on a host whose own `PATH` carries non-store entries
- **THEN** no such entry appears in the sandbox's `PATH`

### Requirement: A sandboxed command's resources are bounded

The sandbox SHALL run the command under a memory ceiling and a task ceiling, and SHALL
disable swap for the run: a memory ceiling alone bounds resident pages, and with swap the
kernel moves them out instead of ending the process.

When no user session scope is available the run SHALL proceed unbounded and SHALL say so on
stderr, rather than appearing bounded.

#### Scenario: An allocation beyond the ceiling is ended

- **WHEN** a command touches more memory than `--mem` allows, with swap disabled
- **THEN** the process is terminated instead of completing
- **AND** a command that stays under the ceiling completes

#### Scenario: The task ceiling is set

- **WHEN** a sandboxed run starts
- **THEN** its cgroup carries `TasksMax`, so a fork storm hits a limit rather than the host

#### Scenario: An unbounded run is announced

- **WHEN** the scope cannot be created
- **THEN** the run proceeds without a ceiling
- **AND** stderr names the absence before the command starts
- **AND** `sandbox-limits-absent-noted` asserts it
