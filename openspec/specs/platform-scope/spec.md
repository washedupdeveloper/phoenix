# platform-scope Specification

## Purpose

Which platforms this flake declares, what closing one removed, and what it takes to
restore it. One system is targeted -- `x86_64-linux` -- because one machine exists, and a
declared system is a promise every `perSystem` output evaluates for it.

## Requirements

### Requirement: The flake declares only platforms it is aimed at

The flake SHALL declare exactly the systems that a machine or a machine template
targets, so a declared system is always one something in the repository builds.

#### Scenario: A declared platform with nothing aimed at it

- **WHEN** a system appears in `systems` and no machine or template targets it
- **THEN** the unit check `test_the_declared_systems_are_the_systems_the_machines_run_on` fails

#### Scenario: The declared set today

- **WHEN** the flake's `systems` is read
- **THEN** it is `[ "x86_64-linux" ]`

### Requirement: An out-of-scope platform costs nothing

A platform that is not declared SHALL NOT leave build inputs, emulation registrations,
templates or CI legs behind, so closing it removes its cost rather than hiding it.

#### Scenario: No arm64 input remains

- **WHEN** the flake inputs are read
- **THEN** no Raspberry Pi input is present
- **AND** `workstation` registers no `aarch64-linux` binfmt emulation

### Requirement: Re-enabling a platform is documented

The repository SHALL name the steps that restore an undeclared platform, so the
decision is reversible without re-deriving it.

#### Scenario: A reader wants a second platform back

- **WHEN** a reader opens the platform-scope document
- **THEN** it lists the template or machine, the `systems` entry and any input the
  template imports as the things to restore
