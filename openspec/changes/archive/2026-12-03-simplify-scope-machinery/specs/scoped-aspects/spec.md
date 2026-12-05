# scoped-aspects

## REMOVED Requirements

### Requirement: An aspect delivered to a machine is global-only

**Reason**: there is no aspect registry to be global-only. The housekeeping settings it
carried are part of `base-system`, and a machine-scoped key can no longer be written
because there is no key.

**Migration**: a machine that needs settings no other machine gets writes them in
`machines/<name>/configuration.nix`; a set several machines share goes into
`modules/clanServices/<service>/` and is scoped by clan tags.
