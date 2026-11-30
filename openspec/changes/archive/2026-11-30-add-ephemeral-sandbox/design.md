# Design

## D1. bubblewrap, not a container runtime

There is no container runtime on either side of this host (`docker`, `podman`, `runc`,
`firejail`, `nsjail` all absent; rootless podman fails at `newuidmap` for lack of setuid).
bubblewrap is in nixpkgs, needs no daemon, no root and no setuid, and was measured working
in this guest: unprivileged user namespaces are available (`user.max_user_namespaces` =
63941) and `--unshare-all` succeeded.

Rejected:

- **Docker/Podman.** A daemon, a multi-GB image, and a cold-pull failure mode. Buys a
  coarser boundary than namespaces already give, at the cost of a service on the host.
- **`systemd-nspawn`.** Present, but needs root; the tool must work unprivileged.
- **The `oci-image-without-runtime` approach.** Correct for *running an image*; wrong here,
  because the requirement is running a command against the host's own store, not unpacking
  a rootfs.

## D2. The store is shared and read-only; nothing else is

`--ro-bind / /` gives the command the whole filesystem read-only, `/nix/store` included, so
every dependency `nix` already realised is present with no copy and no fetch. A process
therefore cannot corrupt the store, and the store's own GC schedule is the only cleanup it
needs — which is exactly the boundary the request draws.

## D3. Dependencies are provisioned outside the sandbox, never inside

A sandboxed process cannot write the store, so `nix build` inside it would fail. Two-phase
by construction:

1. **Provision** on the host, before the sandbox starts: `nix` resolves `--flake DIR`
   (a devshell) and `--pkg NAME` (nixpkgs) to store paths. This is the only step with
   network, and Nix sandboxes it as any build.
2. **Execute** inside the sandbox with the resolved `PATH`.

Consequence: the tool never fetches by itself, and `--share-net` is only for a command that
fetches at run time (a `pip install`, a `cargo fetch`).

## D4. Strict is the default; relaxations are named and announced

The failure this change exists to prevent is a sandbox that silently is not one. So:
network off unless `--share-net`, no host-writable path unless `--worktree`, and every
relaxation prints a line to stderr at start. A caller reading a run's output can tell
whether it had the network.

## D5. Home is masked, not exposed

`--ro-bind / /` alone would let the command read `$HOME/.ssh`, `~/.hermes/auth.json` and the
Windows profile through `/mnt/c`. Those are masked with a tmpfs before the work tree is
bound back, so a command sees the repository it was given and not the credentials beside
it. Same reasoning, and the same mechanism, as the council's `command` proof sandbox.

## D6. Cleanup is structural, not a sweep

Nothing is created on the host to clean up: `$HOME`, `/tmp` and the work tree's upper layer
are tmpfs, which the kernel frees when the last process exits. This is why the tool does not
need a trap, a reaper or a scheduled job — there is no state to reap. `--keep DIR` is the
only way a byte leaves the sandbox, and it is explicit.

A mount namespace is stronger than a temp directory for the same reason: a killed process
cannot leave a directory behind, because it never made one.

## D7. It is a flake output, not a profile install

Same rule as `openspec` and `runner`: a tool the repository depends on is a flake app, so
the version is the one `flake.lock` pins and nothing is installed into a profile.
