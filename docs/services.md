# Services and the guest they run in

## Where the broker runs today

On the host, as `services.mosquitto`. What changed is *where it is written*: it left
`machines/workstation/configuration.nix` for `modules/mosquitto-broker.nix`, so the machine
and the microVM envelope import one file instead of keeping two copies that would drift.

The guest works — see below — but the machine does not declare it yet. A machine that
declared it would move the broker off the host on the next `nh os switch`, and the guest
path has only been proven through the CLI runner, not through `microvm@`. Wiring it is the
last step and it is a decision, not a task: it changes a service that is in use.

```console
sudo scripts/proof-service-vm.sh     # exit 0, six assertions
```

It leaves nothing behind: no forward, no state directory, no fabricated credential. The
guest and the share daemon come down on every exit path, including a failed assertion.

## The guest

`modules/microvms/broker.nix`: 512 MB, one vCPU, an erofs store disk, one volume for
`mosquitto`'s data directory, one declared forward, and a read-only share for the password
hash. qemu, because it is the only hypervisor here offering both user-mode networking (no
tap, no bridge, nothing to clean up) and a store disk.

Measured, on this host, with the script above:

| Claim | Result |
| --- | --- |
| the broker answers on the forwarded port | pass |
| a wrong password is refused | pass |
| the ACL denies a tree outside `plants/#` | pass |
| the hypervisor carries 512 MB and 1 vCPU | pass |
| the port closes when the guest stops | pass |

## Three things that cost time

**The guest's firewall filters the forward.** qemu's user-mode network delivers the
connection to the guest as an ordinary packet on `eth0`, so `networking.firewall` applies.
Without `allowedTCPPorts = [ 1883 ]` the host port accepts, the broker is running, and
nothing ever answers — `mosquitto_pub` hangs until it times out with no error anywhere. It
looks exactly like a broken forward.

**`hashedPasswordFile` is the hash alone.** nixpkgs' mosquitto module builds the guest's
password file as `user:<contents of the file>`. A file made by `mosquitto_passwd` is
`user:hash`, so feeding it in whole yields `plant_monitor:plant_monitor:$7$…` and the broker
dies with `Unable to decode line in password file`.

**A fresh volume is root-owned.** `mosquitto`'s pre-start runs as the `mosquitto` user and
failed with `touch: cannot touch '/var/lib/mosquitto/passwd-0': Permission denied` until the
envelope took ownership of the volume before the service, ordered on the mount.

## The credential, and why it is a share

The hash is a `0400 root:root` file in clan's tmpfs, and it reaches the guest as a read-only
virtiofs share of that generator's own directory — nothing else under `/run/secrets` is
shared. `microvm-virtiofsd@` serves it as root, which is why it can read the file at all.

`microvm.credentialFiles` is the obvious mechanism and cannot work here: it hands the file to
qemu's `-fw_cfg`, the `microvm@` unit runs as user `microvm`, and qemu fails with
`can't load …: Permission denied` while the guest exits 1 in a restart loop.

## What the boundary buys, and what it does not

**Buys:** a separate kernel, a fixed 512 MB / 1 vCPU envelope, one declared persistent path,
one declared listening port, and a service that cannot touch the host's filesystem.

**Does not buy reachability.** The devices still connect in cleartext and the forward is the
same door on the same LAN. The levers for that — a declared listener address, a real
firewall, per-device credentials, TLS — are cheaper than a second kernel and are not in this
change. `design.md` D8 records the correction.

## Retention is not what you might assume

`persistence` is on and the data directory is on the volume, but mosquitto flushes its
database on **SIGTERM**, and stopping a microVM kills qemu rather than signalling the
broker. A retained message can therefore be lost across a stop. The proof does not assert
survival, because it cannot produce a clean shutdown; if retained state matters, the broker
needs a shutdown hook or an autosave interval, and that is a separate change.

## Removing it

`/var/lib/microvms` is root-owned state nothing collects. After a stop,
`rm -rf /var/lib/microvms/broker` removes the guest and its whole persistence.
