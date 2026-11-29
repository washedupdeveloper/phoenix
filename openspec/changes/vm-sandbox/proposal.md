# A VM-confined sandbox

## Why

The bubblewrap sandbox isolates mounts, PIDs and the network namespace, but it shares
the host kernel and the host's nix daemon. Measured on this machine, that leaves three
holes:

- **The store is writable through the daemon.** `/nix/var/nix/daemon-socket/socket` is
  `srw-rw-rw-` and visible inside the sandbox. With a nix client on `PATH`,
  `nix build nixpkgs#hello` added a path to the host store, and `nix-store --realise`
  made the daemon **fetch from cache.nixos.org while the sandbox's own network was
  unshared** — the daemon is a proxy around the network namespace.
- **No resource isolation.** `pids.max=max`, `memory.max=max`; a fork bomb or an OOM
  inside the sandbox reaches the host.
- **One kernel.** A kernel bug is not contained.

A NixOS VM removes all three by construction: separate kernel, separate daemon, a
read-only store share, and memory/CPU fixed at boot. It is also the only boundary that
the repository already knows how to test — `vm-test-run-ports` and `vm-test-run-home`
build here today.

## What this changes

A command runs inside a NixOS guest built by `pkgs.testers.runNixOSTest`, with:

- no default route and no DNS (measured: `BLOCKED`, `NO_DNS`);
- no host filesystem mounted (measured: `/mnt` absent, `/home/nixolotl` absent);
- the store read-only (measured: `overlay ro`, virtiofs lowerdir, `touch` → `NO`);
- memory and cores fixed at boot (measured: 986 MB, 1 CPU).

The guest is destroyed when the command ends. Nothing is written to the host.

## The two open constraints

Measured, not assumed: the test driver shares `/tmp/shared` and `/tmp/xchg` into the
guest over virtiofs, and `eth0` survives `virtualisation.vlans = []`. Both are inert as
configured (no route, no address) but neither is *proven* inert, so both are scenarios
here rather than assumptions.

## Non-goals

- Replacing `nix build`. A derivation is still the strongest boundary for anything
  expressible as one.
- Interactive SSH into a long-lived guest. This is one command per boot.
- Nested virtualisation inside the guest.

## Cost

Measured: 18.4 s from boot to `multi-user.target`, plus ~25 s of evaluation/build for a
cold test derivation (36–44 s total, first run). That is the price of a separate kernel;
the bubblewrap path stays for anything that does not need it.
