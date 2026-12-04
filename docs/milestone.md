# The fleet milestone

What "done" means for this repository, settled with the owner on 2026-10-20, and what
stands between here and it. Item-level work stays in
[`recommendations.md`](./recommendations.md) and is referenced by number, not copied;
the per-machine procedure stays in [`adding-a-machine.md`](./adding-a-machine.md). This
document holds the target and the order, and nothing else.

## The target

**Readiness, not installation** (owner's statement, 2026-10-20): the test of this
milestone is that adding either new machine is *mechanical*. From a clone: create
`machines/<name>/configuration.nix` from a template, declare it once in `clan.nix`,
generate its vars, run the gate, deploy — nothing else touched, nothing researched, and
no step that works only because someone remembered it. The machines below are the test
of that readiness, not the work itself.

Two machines make the target. `workstation` is declared and the gate builds it;
`thinkpad` is not declared yet and joins the flake when there is hardware to declare.
Reachability over SSH with their own secrets is the intent, and only `workstation` has
been exercised:

| machine | architecture | what it is |
| --- | --- | --- |
| `workstation` | `x86_64-linux` | Already exists: a WSL guest on the Windows host, self-managed, no `deploy` block. It keeps the services it has today. |
| `thinkpad` | `x86_64-linux` | A bare-metal laptop, switched locally, secrets in sops on disk. It carries mycelium, power and suspend settings, fingerprint login, file sync and the devshell toolchain — not just boot, an account and dotfiles. Disk encryption is deliberately not in the first install; that decision is the owner's and is deferred, below. |

### Readiness, rehearsed

It has been rehearsed rather than assumed (2026-12-04). A machine created by copying
`templates/machine/bare-metal-x86`, declared with `tags = [ "<name>" ]`, given a key and
generated unattended built `nixos-system-<name>` in 20 seconds once a placeholder
`fileSystems` stood in for the installer's report.

The rehearsal found four things the procedure did not say, and each is now recorded where
it has to hold: a machine's public key must exist at `sops/machines/<name>/key.json`
before any var can be encrypted, and it arrives with the machine; the two password
generators prompt, so an unattended run seeds them from stdin; `sops.age.keyFile` reached
`workstation` from clan and no other machine, so a copied machine evaluated with `null`
and failed an assertion that named neither the file nor the line — the path is now a fleet
value in `modules/clanServices/base-system`; and the gate cannot pass before the hardware
report exists, because `fileSystems` comes from the installer.

What stays unproven is unchanged: a machine that actually runs. Deploy, boot, fingerprint
login, suspend and file sync are exercised by the hardware, not the gate.

Decisions taken with the target. Each one is a constraint on the work below, not a
preference to re-litigate:

- **The transport is clan's mycelium service.** Machines are reachable by overlay
  address, and nothing is exposed to the internet to make that work.
- **arm64 is out of scope.** The Pi that would have been the always-on overlay peer is
  not part of this infrastructure, so that role is unfilled and the MQTT broker on
  `workstation` is reachable only when that host is on. Restoring the platform is
  `docs/platform-scope.md`.
- **Remote machines are deployed to; the workstation is switched.** `clan deploy` over
  SSH for `thinkpad`, local `switch` for `workstation`.
- **CI gates every change and runs at home.** A self-hosted runner on `workstation`,
  because the e2e tier needs `/dev/kvm` and GitHub-hosted runners do not have it. Pull
  requests with that job required before merge.
- **A service that needs a secret becomes a clan service with its own vars generator**,
  declared per machine.
- **Disk encryption is an open decision, not a settled one.** It is deliberately absent
  from the first install, and the deferred entry below carries the consequence it leaves
  behind and the shape it will take when the owner decides. Nothing here should be read as
  a promise that a machine's disk is protected.

## What is already in place

Stated so the gap is sized correctly rather than pessimistically. The gate's three tiers,
the topology model, the sops/age layout with per-machine keys, the tag-driven account and
`sshd-with-certs` instances, and `docs/adding-a-machine.md`'s procedure with the failure
each step prevents all generalize to N machines today. The unit groups are written over
"every machine" and "every home", so a new machine joins the existing assertions instead
of needing new ones. The fleet is not a rewrite.

## The gaps, in order

### 1. The build contract — reached 2026-10-20

- **One platform declared.** `systems` is `[ "x86_64-linux" ]`
  (`docs/platform-scope.md`).
- **Machine templates exist**, read by clan from `clan.templates.machine` in `clan.nix`:
  `clan machines create <name> --template .#bare-metal-x86` (the `.#` selects this flake;
  a bare name selects clan's builtins). Each template carries a `platform.nix` that both
  its skeleton and the `systems` assertion read, so a declared system may lead the
  machine that will use it.
- **One less declaration per machine.** `username` is a global `clan.specialArgs` entry
  now, so a new machine needs the inventory block and nothing else in `clan.nix` — the
  per-machine `_module.args.username` line and the `machines` block are gone.

### 1a. How each machine gets onto its disk

The commands, and the SSH boot something must provide first: [`adding-a-machine.md`](./adding-a-machine.md) step 8.

### 2. The overlay — reached 2026-10-20

- The instance is live in `clan.nix`: clan-core's `mycelium` service, its single `peer`
  role assigned to the tag `all`, so a new machine joins the overlay by construction
  rather than by remembering a tag. `openFirewall` and `addHostedPublicNodes` keep their
  defaults.
- Its generator mints three vars per machine — `key/secret`, and the public `ip/value`
  and `pubkey/value` — and the 14-file/six-generator count in
  [`adding-a-machine.md`](./adding-a-machine.md) follows from that.
- Verified on `workstation`: the service is active, listens on 9651, reports the address
  in `vars/per-machine/workstation/mycelium/ip/value`
  (`5db:53c6:9758:1b11:bd26:854c:c651:5039`), and connects to public peers over TCP and
  QUIC with routes acquired. Being reachable *by another machine* needs a second peer,
  which is what the Pi will be.
- The price of an overlay is exposure, and the gate said so: mycelium opens TCP 9651 and
  UDP 9650/9651, so the `ports` unit group failed until the expected set was edited
  deliberately — which is the assertion working, not an obstacle. `test_the_only_bare_tcp_ports_have_a_reason`
  now names both bare ports and why each cannot be interface-scoped.

### 3. CI — prepared 2026-10-20, one interactive step left

- **Done:** `.github/workflows/gate.yml`, running `nix flake check --keep-going` on a
  self-hosted runner labelled `[ "self-hosted" "linux" "kvm" ]`. One platform is
  declared, so `--all-systems` would be the same work. The runner is this machine
  because the VM tier needs `/dev/kvm`, which a hosted runner lacks.
- **The trust boundary, which is what a self-hosted runner makes urgent.** The runner
  executes the workflow file *and* the flake of whatever ref asks for it, on a WSL guest
  with `/mnt/c` and LAN reach. **The trigger set is the control: `pull_request` is
  deliberately absent**, and a council round is why. The first version narrowed
  `pull_request` with an `if:` that skipped fork PRs — and four of four reviewer samples
  falsified it, correctly: GitHub runs a `pull_request` workflow **from the PR's merge
  commit**, so a fork that edits `gate.yml` deletes its own guard, and this repository is
  public (`"private": false`). What remains in the tree — `permissions: contents: read`,
  `actions/checkout` pinned to a commit with `persist-credentials: false`, and
  **no `--accept-flake-config`** (that flag trusts the `nixConfig` of the tree under test,
  so a PR could add substituters and signing keys and land arbitrary paths in this runner's
  persistent store) — constrains honest runs, not an attacker-authored file. Fork-safe PR
  CI needs the repository's fork-approval policy set to require approval for **all**
  external contributors before the trigger can return; that is a repository setting no file
  can assert, so until then the gate runs on push to `main` and on demand, and the
  pre-merge duty for a same-repository branch is the local `nix flake check`.
  The caches the job needs are ambient in `base-system`; `cache.clan.lol` buys nothing
  here, since clan-core is consumed for its modules only.
- **Done:** the runner itself — `services.github-runners.gate` in the workstation's
  configuration, with `replace = true`: a PAT outlives a single registration, so a restart
  must replace the stale one, and a runner holds no state between jobs. `ephemeral = true`
  for the same reason one level down: one job per registration, so no job inherits
  another's workspace (`Restart = on-success` re-registers). The token var carries
  `restartUnits = [ "github-runner-gate.service" ]` so regenerating a revoked PAT actually
  reaches the service. Two corrections to the original plan: no `kvm` group is needed
  (`/dev/kvm` is mode `666` here), and the credential is a **prompted** var rather than a
  generated one.
- **The one step left, and it is the owner's.** The token is a fine-grained PAT with
  `Administration: read and write` on the repository. Clan's prompt needs a real terminal —
  measured: piping a value into it *and* passing `--fake-prompts` both fail with
  `termios.error: (25, 'Inappropriate ioctl for device')`, so it cannot be scripted:

  ```console
  clan vars generate workstation --generator github-runner-token
  sudo nixos-rebuild switch --flake .#workstation
  ```

  Until it runs, `tokenFile` evaluates to `/no-such-path` — clan's sentinel for "not
  generated yet", which is a normal state and not an error — and the runner fails to
  register, visible in `journalctl -u github-runner-gate`.
- Branch protection on `main` requiring that job: once, when a run has reported at least
  once, because GitHub will not offer a check it has never seen.
- The feature branches carrying this work are pushed; nothing is a pull request until
  the owner opens one.

### 4. The Pi — closed

arm64 and the `nixos-raspberrypi` input were removed on 2026-11-29; the board is not part
of this infrastructure. Restoring it is `docs/platform-scope.md`, not a plan kept here.

### 5. The ThinkPad — when the hardware is in hand

- The bootloader module follows the disk decision, and the hardware config is generated on
  the machine, because the model decides the GPU and the fingerprint specifics and nothing
  here can guess them. Encryption is not part of the first install — it is the deferred item
  below, with its shape fixed there.
- mycelium peer — reachable through the Pi when away from home — power and suspend
  settings, fingerprint login, file sync, and the devshell toolchain.
- `deploy.targetHost` must be the overlay address here, not a LAN name: the machine roams,
  so a LAN address is wrong the first time it leaves the house.

### 6. Services become clan services

- A service that needs a secret declares it as a generator, and only the hash is deployed.
  A service with its own lifecycle moves to its own flake and arrives as an input, so this
  repository keeps the machine and not the service.
- Every later service follows the same shape. That rule is what keeps `vars/` and the
  generators from drifting apart, which is the failure the vars store's secrets exist to
  prevent.

## Deferred on purpose

- **Disk layout** — disko against hand-installed, for both machines, at hardware time.
- **Disk encryption, LUKS2 — deferred, not dropped.** The decision is the owner's, and it is
  deliberately absent from the first install; the consequence is accepted with its size
  named rather than implied. `sops.age.keyFile` is `/var/lib/sops-nix/key.txt`, so a machine's
  own age key sits in plaintext on an unencrypted disk beside the ciphertexts in the
  checkout: a powered-off disk yields the SSH host key, both password hashes, and whatever a
  later generator adds. The sops store protects the repository and the backups, not a stolen
  disk. The shape when it lands is fixed by the unlock story rather than by taste — **LUKS2**,
  because `systemd-cryptenroll` supports only LUKS2 volumes (it stores token metadata in the
  format's JSON area), with `argon2id` key derivation, 4096-byte sectors on an SSD, a TPM2
  enrollment bound to PCR 7 so an unattended reboot stays reachable, and a recovery key kept
  in the sops store. Remember the cost: a firmware update changes PCR 7 and breaks the
  auto-unlock until it is re-enrolled with that key. Adding it later needs no reinstall —
  cryptsetup re-encrypts in place — though a rebuild is the cleaner path for a machine that is
  reproducible from this flake. `pi` is a different answer: no TPM to seal to and no console
  to type at, so a passphrase gate there would lose to unattended operation.
- **Backups.** Offered as the Pi's first job and not chosen: the Pi is a peer first.
- **The Pi's growth path.** The stated intention is that it eventually manages the home
  network (DNS and its neighbours). Building for that now would be a guess, and the
  milestone does not depend on it.
- **Whether services stay on `workstation`** once the fleet is real.

## What "reached" means

`workstation` and `thinkpad` are declared, the gate builds them on the runner, and a
`clan deploy` has changed something on `thinkpad` over SSH without a local switch. Until
the last of those is true, the fleet is declared and not deployed.

The gate is not the only verdict. A **council round on the commit in question must be
`satisfied`** — its exit code, never a reading of its prose — because the gate builds what
the repository asserts and the council reads what the repository does not assert. The round
that verified the readiness state was `.review-council/20261022-215435`: 84.78 against a
minimum of 80, no blocking findings, β 1.0 on all five dimensions. Two rounds before it had
falsified a workflow guard that four of four samples agreed could not hold (section 3), which
is the argument for running it before claiming anything.
