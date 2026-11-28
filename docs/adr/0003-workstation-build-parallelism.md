# ADR-0003: Build parallelism on the workstation

**Status:** Superseded — the cap was removed; see Outcome. · 2026-10-03 / 2026-10-19 · nixolotl

**Decision (spent).** Cap build parallelism in the machine's own config, `max-jobs = 2`
and `cores = 4`, as a *diagnostic*: if the host still powers off under a build that cannot
saturate it, load is exonerated and the fault is the host.

**Outcome.** The cap is gone and `nix.settings` sets neither key, because on NixOS both
defaults already mean "use the machine": `max-jobs = "auto"` → `nproc`, `cores = 0` →
`NIX_BUILD_CORES = nproc`. Measured with 12 derivations sleeping 5 s: **6 s** at the
defaults, 12 s at the cap, 62 s at `max-jobs = 1`. The power-off was tracked to host
firmware (X3D Gaming Mode halving the core count), not to load.

**Two traps worth keeping.** `cores = 1` is a *downgrade* from the default `0`, which
means "all cores". And the bare `nix.conf` default for `max-jobs` is `1` while the NixOS
module's is `"auto"`: deleting the setting serialises builds on bare Nix and does nothing
here.

**Why this file survives its own decision.** The tempting move on any future power-off is
to re-add the cap; that was tried, measured, and it was not the cause.
