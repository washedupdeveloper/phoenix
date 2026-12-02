# Drop the MQTT broker from this repository

## Why

The broker is moving to its own flake, imported as an input when it is wanted. Keeping a
copy here costs a service module, a microVM envelope, a credential generator, a vars tree,
a topology workaround, a check, a proof script, a unit-test group and a page — and every
one of them would have to be kept in step with a second implementation that lives
elsewhere. Two homes for one service is the drift this repository's rules exist to
prevent.

The broker was also the only reason for several pieces of surface: the `mkForce` override
of nix-topology's service details, the `:1883` firewall rule, and the `microvm` flake
input. None of that survives the move, so none of it stays here.

## What changes

Removed: `modules/mosquitto-broker.nix`, the microVM envelope under `modules/microvms/`,
`modules/flake/service-isolation-check.nix`, `scripts/proof-service-vm.sh`,
`docs/services.md`, the `mosquitto-plant-monitor` vars generator and its tree, the
listener-render unit test and its helper, the topology `details` override, the `:1883`
firewall rule, the `microvm` input with its two cache entries, and the unmerged
`openspec/changes/host-services-in-microvms/` that described the envelope.

Doc references are **removed**, not rewritten: a page describing a service that is no
longer here is worse than no page.

## Non-goals

- **Not reimplemented here.** A stub, an option, or a disabled module would be the second
  home this change exists to remove.
- **Not a service framework.** The rule for the next service that needs a secret is stated
  in `docs/milestone.md`; no code is added for it.
- **Not a branch deletion.** `feat/host-services-in-microvms` is left in place; its commits
  are the record of the envelope, and deleting a branch is the owner's call.
