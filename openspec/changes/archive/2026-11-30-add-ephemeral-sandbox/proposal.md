# Ephemeral Execution Sandbox

## Why

An agent that tries several approaches to finish one task leaves debris: stray files in
`$HOME`, half-built trees, stray config, clones under `/tmp` that survive reboots, and
processes still holding ports. The WSL guest's `/tmp` is disk-backed and never auto-cleaned
(measured: ~5,980 entries on this machine), so "it will get cleaned up" is false.

The security case is stronger. Agent shell work today runs as the invoking user with the
whole filesystem and the network writable, and WSL2 does not contain it: `WSLInterop` is
enabled, so Linux-side code executes Windows binaries, and `/mnt/c/Users/<user>` is
readable and writable. There is no isolation between an agent's experiment and the rest of
the system.

Nix already has the one real sandbox on this host — a build gets private mount, PID, UTS
and network namespaces, `$HOME=/homeless-shelter`, `/home` empty, a private `/tmp`, no
`/etc/resolv.conf`, and store writes that do not persist. The gap is that it only applies
to *derivations*: `nix develop`, `nix shell` and `nix run` run as the user with full access.
This change closes that gap with a single primitive, so there is one thing to reach for
instead of a rule each agent must remember.

## What changes

A `sandbox` command, exposed as a flake app (`nix run .#sandbox -- …`) and on the devshell
`PATH`, that runs one command inside bubblewrap in strict mode: all namespaces unshared
(including network), a cleared environment, a read-only `/nix/store`, a read-only system,
and a private `$HOME` and `/tmp`. The only writable path is a scratch directory removed on
exit, so the host is unchanged when the command ends.

Two explicit opt-ins relax that, and neither is a default:

- `--share-net` restores the network, for a command that must fetch a dependency.
- `--worktree` overlays one directory, for a command that must build in a repository; the
  writes land in a tmpfs upper layer and vanish.

Every relaxation is announced on stderr and recorded, so a run that had the network is
never mistaken for one that did not.

## Non-goals

- **Not a replacement for `nix build`.** A derivation is still the stronger boundary and
  the right place for anything expressible as one.
- **Not a package manager.** The tool runs what `nix` already provisioned; it does not
  fetch or install.
- **Not a network policy engine.** `--share-net` is the whole of the network control.
- **Not a seccomp sandbox.** Namespaces and mount policy are the boundary. A kernel
  exploit is out of scope, and the store is readable by design.
