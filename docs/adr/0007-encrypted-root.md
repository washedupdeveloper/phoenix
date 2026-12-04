# ADR-0007: An encrypted root, unlocked by a passphrase

**Status:** Accepted, 2026-12-04.

## The problem

A machine's sops age key sits at `/var/lib/sops-nix/key.txt`. On an unencrypted disk a stolen
machine yields it, and with it every ciphertext in the checkout: the SSH host key, both
password hashes, the mycelium identity — and, because `sops/secrets/workstation-age.key` is
committed and encrypted to the user's key, `workstation`'s key and the binary-cache signing
key with it. One stolen laptop was the root of the fleet's trust.

Measured before deciding: 17 encrypted var files and 2 sops secrets travel with every clone;
`sops/machines/workstation/key.json` is public and harmless; `sops/secrets/workstation-age.key`
is the private half, encrypted to the user's key and one other recipient.

## Decision

The root filesystem is LUKS, described in `disko.nix` beside each bare-metal machine, with the
passphrase asked for at install and at every boot. `/boot` stays an unencrypted vfat ESP,
because the bootloader has to read it before anything can ask for a passphrase.

## Options rejected

- **TPM2-bound unlock on PCR 7.** This is the end state the milestone's deferred entry
  described, and it is not this step: it needs a machine to enrol against, and a policy a
  firmware update breaks. It becomes a second key slot on the same volume — no reinstall.
- **Re-rooting the key graph without encryption.** Each machine's key generated on it and
  never committed, the user's key on a hardware token or outside the home. It shrinks the
  blast radius and is worth doing on its own; it is not an alternative, because the disk
  would still hold the ciphertexts and that machine's identity.

## What this protects and what it does not

Protects: a powered-off machine that leaves the house, including the clone on it.
Does not protect: a running machine with an attacker at the keyboard or in the session; the
unencrypted `/boot`, whose kernel and initrd can be rewritten without the passphrase (secure
boot is a separate decision); or the memory of a suspended machine. Hibernation writes an
image containing the keys, so if it is ever enabled it belongs on the encrypted volume.

## Consequences

- A passphrase is typed at every boot, including after a crash.
- The recovery path is decided here: while installing, add a second key slot with a generated
  recovery passphrase and keep it in the sops store (`clan secrets set luks-recovery-<name>`),
  never on the machine. With both lost the machine is rebuilt from this flake rather than
  recovered, which is possible because everything except local data is declarative.
- `sops.age.keyFile` stays where it is; the file is simply inside the encrypted root now.
- Changing the passphrase needs `cryptsetup` against the partition; no reinstall, and no
  data rewrite.

## Evidence

- A machine created from `templates/machine/bare-metal-x86` in a throwaway worktree evaluates
  with `boot.initrd.luks.devices.cryptroot.device = "/dev/disk/by-partlabel/disk-main-root"`,
  `fileSystems."/"` ext4, and `/boot` vfat.
- It builds: `nixos-system-luks-26.11.20260929`, exit 0 in 19 seconds.
- The initrd that runs before `/` is mounted carries `cryptsetup-2.8.8` and its `-bin`
  companion in its closure.
- The disko module is inert where no layout is declared: `workstation` has no `disko.devices`
  entry, no luks device and no fileSystems, and still builds.

## Addendum, 2026-12-04: the escrow was stale

The committed copy of the machine's private key (`sops/secrets/workstation-age.key`, since
moved to `sops/escrow/`) decrypted to `age1mykgezh…`, not to the machine's
`age1h9za8…`. It was an older workstation key. It opened the existing var ciphertexts —
they name it as a recipient — so it looked correct while being unable to restore the machine
it claimed to describe.

Replaced with the live key, encrypted to the two user keys, and verified: decrypting the
escrow and deriving its public half gives `age1h9za8…`, byte-identical to
`sops/machines/workstation/key.json`. The procedure and that verification live in
`sops/escrow/README.md`.

Two things this does not fix. `sops/secrets/` implied a deployable secret where this is a
backup, which is why it moved. And the gate cannot verify an escrow: decryption needs a key
the gate must not hold, so the check is manual and documented instead of automated.

## Addendum 2, 2026-12-04: the link this repository cannot close

`workstation` is a WSL guest. Its root filesystem is a virtual disk file on `C:`, so LUKS on
the guest would encrypt a file inside another filesystem — it protects nothing that the host
disk does not already protect. The chain for that machine is:

```text
C: (BitLocker?) → the WSL virtual disk → ~/.config/sops/age/keys.txt (the user key)
  → sops/escrow/workstation.age → /var/lib/sops-nix/key.txt → every var
```

Two links were tightened here: the user key file was mode 644 and is now 600, and the escrow
was stale and is now the live key, verified. The first link is outside the flake. Reading it
needs Administrator:

```powershell
Get-BitLockerVolume -MountPoint 'C:' | Select-Object ProtectionStatus, EncryptionPercentage
```

`ProtectionStatus` must be `On`. If it is `Off`, the user key and the machine key sit in the
clear on a disk that leaves the house with the laptop, which is the same problem this ADR
fixed for bare metal. Enabling it is a Windows action with a recovery key to escrow, not a
change to this repository — and it is the only remaining unencrypted copy of the fleet's root
of trust.
