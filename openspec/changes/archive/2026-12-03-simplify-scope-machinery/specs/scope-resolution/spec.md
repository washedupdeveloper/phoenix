# scope-resolution

## REMOVED Requirements

### Requirement: A scope resolves to the single most specific entry

**Reason**: the resolver is deleted. Its one caller was the aspect collector, which no
longer exists; no other code resolved a scope.

**Migration**: none. A consumer that needs to choose between matching keys can read the
resolution rules in `docs/adr/0005-scoped-aspects.md` and `git show 885e135:lib/scope.nix`.

### Requirement: Resolution is demand-driven

**Reason**: there is no resolution left to be lazy about.

**Migration**: none.

### Requirement: An aspect is selected per machine through one instance

**Reason**: there is no aspect selection. Modules reach a machine through the single
`imports` instance, which is clan's own seam.

**Migration**: none.

### Requirement: A null target axis is refused

**Reason**: there is no target and no axis. The refusal existed because a resolver could
not validate a config-derived argument without recursing.

**Migration**: none.
