# Design

## D1. Delete, do not disable

A disabled module leaves the credential generator, the vars tree and the tests in place,
so the repository would still own the service while claiming not to run it. The whole
surface goes together: module, envelope, check, proof script, page, generator, tree, test,
override, firewall rule, input.

## D2. A branch is not a reason to keep a file

`feat/host-services-in-microvms` carries the microVM envelope in four commits
(`567a563..d385b5e`). `d385b5e` is an ancestor of this branch, so the files are gone from
the tip but present in history: `git show d385b5e:modules/microvms/broker.nix` recovers one
without a checkout, and `git log --diff-filter=D -- modules/microvms/` finds the deletion.

**Rejected:** keeping `modules/microvms/broker.nix` "for later". Git has it at `d385b5e`;
a file kept for later is paid for on every read, and the commit is the record.

## D3. Docs are deleted, not softened

`docs/services.md` described the guest, its forward and its credential path. Every
statement in it is about code that no longer exists, so the file is removed. The two
passages that survive as *rules* — "a service that needs a secret declares a generator"
and "a service with its own lifecycle moves to its own flake" — are restated in
`docs/milestone.md` without the example.

**Rejected:** rewriting the page as "how the broker would look if imported". That is a
design document for a flake this repository does not own.

## D4. The nix-topology workaround dies with its subject

ADR-0002 recorded a `mkForce` override of `services.mosquitto.details`, because the
extractor interpolates a `listener.address` that nixpkgs declares `nullOr str` and defaults
to null. With no listener there is nothing to render, so the override and the unit
assertion that pinned it are deleted rather than generalised. The upstream bug is real and
remains unfiled; the `recommendations.md` row that said "fixed locally" is removed because
there is no local fix left.

## D5. One commit, on this branch, and why

The removal and the feature are separate OpenSpec records, but they share one commit.
`flake.nix` and `tests/unit/default.nix` are edited by both, and splitting by hunk would
make the first commit unbuildable -- `flake.nix` would reference the registry before the
registry exists. A commit that does not build is worse than a commit that does two things.
Reverting the feature is therefore a revert of `lib/`, `modules/aspects.nix` and the two
edited files, not a `git revert` of one commit.
