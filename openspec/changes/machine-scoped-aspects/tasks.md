# Tasks

Each task names the command that proves it. The repo gate is
`nix flake check --keep-going`.

## 1. Reproduce the defect as a failing test

- [ ] 1.1 A check adds a machine-scoped entry beside the global one and evaluates
      `nixosConfigurations.workstation`, asserting the scoped module lands.
      It fails now, for the documented reason. This is the acceptance test, written first.
      Prove: `nix build .#checks.x86_64-linux.scoped-aspects` fails with
      `infinite recursion encountered`

## 2. Find a seam that survives measurement

- [ ] 2.1 Candidate 1 — does a module read `inventory.machines.<name>` without `config`?
      Prove: a throwaway `nix eval` reading it from the machine's module arguments
      (`nix eval --impure --json --expr '…config.networking.hostName…'`), recorded in
      `design.md` under D3 with the outcome
- [ ] 2.2 Candidate 2 — is there a per-machine `extraModules` or a specialArg seam?
      Prove: `grep -n 'extraModules' clan.nix` plus the same evaluation, recorded under D4
- [ ] 2.3 Candidate 3 — a variant instance delivered by `selectExports`.
      Prove: `nix eval --impure --expr '…selectExports ":::workstation"…'` returns the
      variant set, recorded under D5

## 3. Implement the survivor, or record that none survived

- [ ] 3.1 Implement the first candidate that evaluates. Task 1.1 passes.
      Prove: `nix build .#checks.x86_64-linux.scoped-aspects`
- [ ] 3.2 Or, if none survives: amend both specs to global-only and strike the scoped claim
      from the archived change, ADR-0005 updated with the measurement.
      Prove: `grep -c 'machine-scoped' openspec/specs/scoped-aspects/spec.md` is 0, and
      `nix flake check --keep-going` is green

## 4. Record it

- [ ] 4.1 The surviving mechanism is in the living spec with a scenario that names the
      machine-scoped entry actually being delivered.
      Prove: `grep -n 'machine-scoped entry lands' openspec/specs/scoped-aspects/spec.md`
- [ ] 4.2 ADR-0005's status line names the outcome (implemented, or global-only).
      Prove: `grep -n 'Status' docs/adr/0005-scoped-aspects.md`
