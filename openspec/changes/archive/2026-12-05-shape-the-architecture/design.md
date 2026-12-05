# Design

## D1. One axis: audience

A file's home is decided by *who it is for*, and only by that: per-system, per-machine-set,
per-user, per-machine. The alternative — a feature axis, so `shell` holds both its system and
user halves in one directory — was measured against the tree before choosing. `fish` and
`ssh` are the only features that span classes, and the split is not duplication: `base-system`
enables fish as a login shell and states that `modules/home/shell.nix` is the target of every
integration; the user half configures the shell itself. One axis makes "where does this go" a
total function with a rule per answer. Two axes make it a judgement, and every new file repeats
the judgement.

Rejected: co-location by feature. It buys one hop for the reader and costs the property that a
directory's contents share one audience.

## D2. The map is derived, never drawn

`topology.nix` earns its place because nix-topology computes the picture from the evaluated
model. A hand-maintained architecture diagram is prose in SVG, and prose about a layout is true
until the next move. `packages.architecture` therefore reads the clan inventory (instances,
roles, tags, machines) and the file tree, and emits both a Mermaid graph for humans and JSON for
anything that wants to query it. `checks.architecture` asserts every domain and every machine is
in the output, so a map that has gone blind fails the gate.

## D3. Rules are a check, not a paragraph

Each rule is a failure with a filename in it. A rule that only a reviewer can enforce is the
state the repository is in now, and two violations survived it. The check runs over the flake
source — the tracked tree — so it sees exactly what is published.

Rejected: a pre-commit-only check. `./bin/gate` and CI must fail too, or the rule protects
whoever remembers to run the hook.

## Falsifiers

- D1 fails if a feature's two halves ever carry the same setting, because then one axis cannot
  place it.
- D2 fails if the map needs an annotation a machine does not already carry (a hand-kept tag):
  that is a drawing with extra steps.
- D3 fails if a rule cannot be broken on purpose in a test.
