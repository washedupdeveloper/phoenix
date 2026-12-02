# Services and the guest they are meant to run in

## Where the broker runs today

On the host, as `services.mosquitto`, exactly as before. What changed is *where it is
written*: it is no longer an inline block in `machines/workstation/configuration.nix` but
`modules/mosquitto-broker.nix`, imported by the machine. The reason is the guest below --
one file, two consumers -- and the move is a refactor: the listener, the account, the ACL
and the hash path are the same, and the machine's toplevel builds to the same service.

## The guest, and where it stands

`modules/microvms/broker.nix` is the envelope for running that same module as a NixOS
guest under `microvm.nix`: 512 MB, one vCPU, one disk image for `mosquitto`'s data
directory, one declared forward, and a read-only share for the password hash.

**It does not serve yet, and the machine therefore does not declare it.** Wiring it in
would take the broker off this host on the next `nh os switch` and leave `tcp/1883`
answering nothing. What is measured:

| Step | State |
| --- | --- |
| the guest builds against this flake's pinned nixpkgs | yes |
| the guest boots and reaches a login prompt | yes |
| its credential share and its state volume mount | yes |
| `microvm@` starts it with the declared envelope | not wired into the machine |
| mosquitto starts inside it | **no** |

The first failure was `mosquitto-pre-start: touch: cannot touch '/var/lib/mosquitto/passwd-0':
Permission denied` -- a fresh ext4 volume is root-owned and the pre-start runs as
`mosquitto`. `systemd.services.mosquitto-state-owner` in the envelope fixes that ordering
(`RequiresMountsFor` the volume, `before` the broker), and the permission error is gone; the
unit still fails to start, and the remaining cause is not yet identified. Until it is, the
broker stays on the host.

## What the boundary would and would not buy

**Would:** a separate kernel, a fixed 512 MB / 1 vCPU envelope, exactly one declared
persistent path, exactly one declared listening port.

**Would not:** reachability. The plant devices still connect to `tcp/1883` in cleartext and
the forward is the same door on the same LAN. A guest relocates the *blast radius*, never
the *exposure*. The levers for exposure -- a declared listener address, a real firewall,
per-device credentials, TLS -- are cheaper than a second kernel and are not in this change.
`openspec/changes/host-services-in-microvms/design.md` D8 records that correction.

## The credential, and why it is a share

The hash is a `0400 root:root` file in clan's tmpfs. Two delivery mechanisms were tried:

- **`microvm.credentialFiles`** hands it to qemu's `-fw_cfg`. It cannot work here: the
  `microvm@` unit runs as user `microvm`, so qemu cannot open a root-only file
  (`can't load ...: Permission denied`), and the guest exits 1 in a restart loop.
- **A read-only virtiofs share of the generator's own directory** is served by
  `microvm-virtiofsd@`, which runs as root. It mounts, and it is what the envelope declares.

The guest reads `/run/secrets/mosquitto/<name>`. Nothing from `/run/secrets` beyond that one
generator's directory is shared.

## If you want to try it

The envelope is reachable without touching the machine:

```console
sudo scripts/proof-service-vm.sh          # builds, boots, asserts -- port 18830
```

It fabricates its own test credential by default (the real plaintext is deliberately not on
this host); `PASSWORD=...` uses clan's real hash instead. It exits non-zero today at the
broker step, and that is the honest signal.

`scripts/proof-service-vm.sh` is also why the gate does not boot this guest: nested inside a
`runNixOSTest` node it never finds its store disk and runs about ten times slower than wall
clock. The gate check, `checks.service-isolation`, asserts the envelope's declared shape and
nothing that needs a kernel.

## Removing it, later

`/var/lib/microvms` is root-owned state that nothing collects. When the guest does run,
deleting it is `systemctl stop microvm@broker` then `rm -rf /var/lib/microvms/broker`, and
the broker's whole persistence is the one image inside it.
