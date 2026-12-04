# ephemeral-execution

## ADDED Requirements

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
