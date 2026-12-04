# Adding a machine

Every failure below still **evaluates** — no account, a wrong `stateVersion`, a node
attached to nothing — so only the gate's assertions turn them into errors.

**0. Create it from a template.** The skeleton exists so that the two lines a
hand-copied file forgets — the platform and the topology stub — are already right:

```console
clan machines create thinkpad --template .#bare-metal-x86    # x86_64, systemd-boot
clan templates list                                          # what else is on offer
```

The `.#` is load-bearing: a bare name is looked up in clan's **builtin** templates, so
`--template bare-metal-x86` fails while `clan templates list` still shows it under
`inputs.self`. Run from `nix develop`. A template is a directory copy that never learns
the machine's name, which is why the hostname comes from
`config.clan.core.settings.machine.name`.

**1. What the template leaves you.** `machines/<name>/configuration.nix` — found by
convention once the machine exists, there is no import list:

```nix
{ config, lib, pkgs, ... }:
{
  nixpkgs.hostPlatform = import ./platform.nix;   # the template's platform, as data
  networking.hostName = config.clan.core.settings.machine.name;
  topology.self = { parent = "home-router"; interfaces.eth0.network = "lan"; };
}
```

Edit what only this machine knows — an interface name, a second disk, a service — and
leave the derived lines alone. A laptop that reaches the network only over wifi wants
`interfaces.wlan0` instead of `eth0`; the name is descriptive, and the gate asserts
only that the *network* exists.

`disko.nix` sits beside `configuration.nix` and is imported by it: the ESP, the LUKS root and
the filesystem inside it are decided once for every bare-metal machine, and only `device`
waits for the hardware ([`adr/0007`](./adr/0007-encrypted-root.md)).

**2. Declare it in `clan.nix`.** One block; `username` is a global `clan.specialArgs`
entry, so a new machine needs nothing else there:

```nix
inventory.machines.<name> = {
  tags = [ "<name>" ];                  # clan adds `all` and `nixos` itself
  deploy.targetHost = "192.168.68.110"; # only if you deploy to it remotely
};
```

`clan machines create` also writes an `inventory.json`, and clan merges the two — but
`test_every_machine_is_in_the_inventory` reads the block above, so it is not optional
even though a directory plus a derived inventory would evaluate without it.

`deploy.targetHost` is for a machine you deploy to rather than switch on locally;
`workstation` has none, being self-managed. **`all` is reserved**: clan adds `all` and
`nixos`, so `tags = [ "pi" ]` reads back `[ "pi" "all" "nixos" ]`.
`user-nixolotl` and `home-manager` are on `tags.all`, so every machine gets the account
and home. Do not enumerate machines by name on those instances — that builds, boots,
and has no account or dotfiles; `test_there_is_one_home_per_machine` fails.

**3. `git add` the new directory.** Nix only sees tracked files: an untracked
`machines/<name>/configuration.nix` evaluates as absent and fails with `error:
Neither nixpkgs.hostPlatform nor the legacy option nixpkgs.system has been set.` —
which reads like a missing setting, not an untracked file.

**4. Register the machine's key, then generate its vars — both block the build.**

Before a var can be encrypted, clan needs the machine's own public key at
`sops/machines/<name>/key.json`: a one-element list,
`[{"publickey":"age1…","type":"age"}]`. The key is minted on the machine at install and
registered by `clan secrets machines add`; a machine with `vars/` but no key file fails
generation with a message that names sops, not the missing file.

Before the machine exists there is no key to register, so the gate cannot pass before the
machine is installed or its key is invented. A rehearsal invented one with
`age-keygen -o /tmp/k`, writing the public half into that JSON, and the machine then built.
The private half decrypts every secret in `vars/`, so delete it the moment the public key is
written — `rm -f /tmp/k` — and never commit it. It is a throwaway regardless: the installer
mints the real key, and the vars are regenerated against it.

Two generators — `user-password-<user>` (`nixolotl` in this fleet) and `user-password-root` —
**prompt**, and a pipe
cannot answer a prompt: `termios.error: (25, 'Inappropriate ioctl for device')`. Seed them
from stdin, and the rest of generation runs unattended:

```bash
m=thinkpad                                  # the machine's name
u=nixolotl                                  # the account's generator name
read -rsp "password for $u: " pw || exit 1
echo
printf '%s\n' "$pw" | clan vars set "$m" "user-password-$u/user-password"
read -rsp "root password for $m: " pw || exit 1
echo
printf '%s\n' "$pw" | clan vars set "$m" user-password-root/user-password
unset pw
clan vars generate "$m" || exit 1
git add vars/
```

A key invented before the machine exists only rehearses the build — the installed machine
cannot decrypt vars encrypted to it. Once step 8 has registered the real key, delete the
rehearsal vars and generate again (`rm -rf "vars/per-machine/$m" && clan vars generate
"$m"`), then commit. A machine left on vars generated against a throwaway key boots
without its secrets.

Not optional, and not only the state version: `sshd-with-certs` gives the machine an SSH
host key and `users` a password hash, and the toplevel will not build without them — the
gate reports `error: File 'ssh.id_ed25519.pub' at 'per-machine/<name>/openssh' does not
exist.` at `checks.x86_64-linux.nixos-<name>`.

`vars/per-machine/<name>/` is what the generators wrote — `clan vars list <name>` is the
list, not this page. Only the **secret** vars are sops/age-encrypted, so committing `vars/` is
correct and hand-writing the secret ones is not: `state-version` can be emulated, the key material
cannot. The public vars — the mycelium address, the SSH public keys, the state version — are plain
files under `<group>/<name>/value`, which is why a clone shows `26.05` without decrypting
anything. At rest means **for the repository**: the machine's own key sits at
`/var/lib/sops-nix/key.txt` inside the LUKS root
([`adr/0007`](./adr/0007-encrypted-root.md)), so a powered-off disk yields nothing without
the passphrase, while the Git host and the backups are protected by the encryption of
`vars/` itself.

`state-version` is frozen at creation, not tracked: generation writes the release the flake
pins *at that moment* (`26.11` today), and the machine reads the var rather than
`lib.version`, so editing the file changes the config and a later bump cannot move an
existing machine. A new machine therefore need not equal an older one — `26.05` and `26.11`
are both correct, each pinned where it was installed. Measured: a rehearsal machine on this
flake generated `26.11`, read back `26.11`, and read `26.05` after the var was edited.

**5. Give it a place in the topology.** Not in `topology.nix`, which holds the
non-NixOS devices (router, Windows host, uplink); machines are derived from their own
config, so this goes in `machines/<name>/configuration.nix`:

```nix
topology.self = {
  parent = "home-router";                # required; the gate asserts it exists
  interfaces.eth0.network = "lan";       # must be a network topology.nix defines
  interfaces.eth0.addresses = [ "192.168.68.110/24" ];
};
```

Without it the machine still builds and renders a node — empty, attached to nothing
— and `test_every_machine_declares_its_guest_relationship` fails.

**6. Add its architecture to `systems` if new.** A build contract: every `perSystem`
output must build for every declared system, and the reverse check fails a declared
system that nothing aims at. Only `x86_64-linux` is declared, so a machine on anything
else needs the platform restored first — `docs/platform-scope.md` lists what a close
removed (the template, the input, any emulation registration) and the order to restore
it in. The VM tier is skipped on a foreign platform by decision —
`modules/flake/tests.nix` gates it — because a QEMU guest of an emulated system is
nested emulation, and `docs/testing.md` says why.

**7. Run the gate:** `nix flake check --keep-going`. It builds the machine you are on.
`--all-systems` adds every declared platform; with one declared system it adds nothing.
Expect a first failure; these assertions catch a half-added machine, in
firing order:

| assertion | what it caught |
| --- | --- |
| `test_every_machine_is_in_the_inventory` | declared in `machines` but not in `inventory.machines` |
| `test_every_inventory_machine_carries_a_tag` | in the inventory with no tags, so no service reaches it |
| `test_every_machine_carries_a_normal_user` | the account is only a shell stub — `base-system` sets `users.users.<user>.shell` everywhere, so the attribute existing is no evidence |
| `test_there_is_one_home_per_machine` | no home-manager importer, so no dotfiles, git identity or signing key |
| `test_state_version_is_pinned` | step 4 skipped |
| `test_host_name_matches_the_machine_name` | `networking.hostName` disagrees with the machine's name |
| `test_every_machine_declares_its_guest_relationship` | step 5 skipped — no `topology.self`, so the machine is a node attached to nothing |
| `test_every_machine_runs_on_a_declared_system` | architecture missing from `systems` |

Assertions in `tests/unit/*.nix` go over `named` (every machine) or `hmUsers` (every
home) with `expected = true`, or as a `subtractLists` against the declared set with
`expected = [ ]` — never against a literal list, which fails the next machine *for
existing* and whose obvious fix disables the assertion for the machine just added.

A bare-metal machine **cannot pass the gate before its hardware report exists**: `fileSystems`
comes from `nixos-generate-config` on the target, and without it the build stops at
`The 'fileSystems' option does not specify your root file system` — an assertion that is not
in the table below, because no assertion in this repository can see a disk. Run step 8 first,
or supply a placeholder `fileSystems."/"` to rehearse the rest of the path; the rehearsal
that proved this procedure built `nixos-system-<name>` in 20 s once the placeholder was in.

**8. Getting it onto a disk.** The layout is `machines/<name>/disko.nix`, and its only
machine-specific line is `device` — take the by-id from the target, never `/dev/sda`. Then
`clan machines init-hardware-config <name> --target-host root@<ip>` writes the hardware
report beside it, and `clan machines install <name> --target-host root@<ip>` partitions,
formats and installs. Both need the target reachable over SSH, so something has to be
booted first — an installer image or the vendor's OS.

disko asks for the LUKS passphrase; it is stored nowhere in the repository. Add a recovery
slot while you have the disk open — `cryptsetup luksAddKey` on the root partition — and keep
that passphrase in the sops store (`clan secrets set luks-recovery-<name>`), never on the
machine. With both lost the machine is rebuilt from this flake rather than recovered.
