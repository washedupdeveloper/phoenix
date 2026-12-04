# Milestone: one machine, declaratively

**Status:** 2026-12-04. The fleet is `workstation`. A second machine is out of scope until
the owner says otherwise, and nothing here plans one.

## The target

`workstation` — a WSL guest on the Windows host — is managed entirely from this flake: its
account, services, secrets and topology are declared, the gate builds it, and a switch from
a clean clone reproduces it. Nothing on the machine is hand-edited, and nothing in the
repository describes a machine that does not exist.

When a second machine is wanted, the template and the procedure it needs come back from the
history of this document (before 2026-12-04), not from a plan kept here.

## What is already in place

- The gate: three tiers (unit, build, e2e), `nix flake check` green, run by CI on push.
- **The repository is public** (`washedupdeveloper/phoenix`) and safe to read: ten secret
  blobs are sops envelopes, the escrow is an age file, the `machines/` and `users/` entries
  under each secret are symlinks to it, and no private key appears in the history.
  `checks.repo-secrets` keeps that true — a plaintext secret in `vars/`, `sops/` or `docs/`
  fails the gate.
- The topology model: this machine is a node with a parent and an interface.
- sops/age with a per-machine key: the **secret** vars are encrypted, the public ones are
  not, and the key is escrowed in `sops/escrow/` with a verification command.
- Tag-driven services: `user-nixolotl`, `home-manager`, `sshd-with-certs`, `mycelium`.
- The unit groups are written over "every machine" and "every home", so they hold for one
  machine today and for more if that changes.

## Gaps

### 1. The build contract — reached 2026-10-20

`systems` is `[ "x86_64-linux" ]` (`docs/platform-scope.md`), the machine declares its
platform in its own configuration, and `username` is a global `clan.specialArgs` entry —
nothing per-machine restates it.

### 2. The overlay — reached 2026-10-20

- The instance is live in `clan.nix`: clan-core's `mycelium` service, its single `peer`
  role on the tag `all`. `openFirewall` and `addHostedPublicNodes` keep their defaults.
- Its generator mints three vars — `key/secret`, and the public `ip/value` and
  `pubkey/value`.
- Verified on `workstation`: the service is active, listens on 9651, reports the address in
  `vars/per-machine/workstation/mycelium/ip/value`
  (`5db:53c6:9758:1b11:bd26:854c:c651:5039`), and connects to public peers over TCP and
  QUIC with routes acquired.
- The price of an overlay is exposure, and the gate said so: mycelium opens TCP 9651 and
  UDP 9650/9651, so the `ports` unit group failed until the expected set was edited
  deliberately — the assertion working, not an obstacle.
  `test_the_only_bare_tcp_ports_have_a_reason` names both bare ports and why neither can be
  interface-scoped.

### 3. CI — prepared, one interactive step left

- **Done:** `.github/workflows/gate.yml`, running `nix flake check --keep-going` on a
  self-hosted runner labelled `[ "self-hosted" "linux" "kvm" ]`. One platform is declared,
  so `--all-systems` would be the same work. The runner is this machine because the VM tier
  needs `/dev/kvm`, which a hosted runner lacks.
- **The trust boundary, which is what a self-hosted runner makes urgent.** The runner
  executes the workflow file *and* the flake of whatever ref asks for it, on a WSL guest
  with `/mnt/c` and LAN reach. **The trigger set is the control: `pull_request` is
  deliberately absent**, and a council round is why. The first version narrowed
  `pull_request` with an `if:` that skipped fork PRs — and four of four reviewer samples
  falsified it, correctly: GitHub runs a `pull_request` workflow **from the PR's merge
  commit**, so a fork that edits `gate.yml` deletes its own guard, and this repository is
  public (`"private": false`). What remains in the tree — `permissions: contents: read`,
  `actions/checkout` pinned to a commit with `persist-credentials: false`, and
  **no `--accept-flake-config`** (that flag trusts the `nixConfig` of the tree under test) —
  constrains honest runs, not an attacker-authored file. Fork-safe PR CI needs the
  repository's fork-approval policy, which no file can assert; until then the gate runs on
  push to `main` and on demand, and the pre-merge duty for a same-repository branch is the
  local `nix flake check`.
- **Done:** the runner itself — `services.github-runners.gate` in the workstation's
  configuration, with `replace = true`: a PAT outlives a single registration, so a restart
  must replace the stale one. `ephemeral = true` for the same reason one level down. The
  token var carries `restartUnits = [ "github-runner-gate.service" ]` so regenerating a
  revoked PAT reaches the service. No `kvm` group is needed (`/dev/kvm` is mode `666`), and
  the credential is a **prompted** var rather than a generated one.
- **The one step left, and it is the owner's.** The token is a fine-grained PAT with
  `Administration: read and write` on the repository. Clan's prompt needs a real terminal —
  measured: piping a value into it *and* passing `--fake-prompts` both fail with
  `termios.error: (25, 'Inappropriate ioctl for device')`, so it cannot be scripted:

  ```console
  clan vars generate workstation --generator github-runner-token
  sudo nixos-rebuild switch --flake .#workstation
  ```

  Until it runs, `tokenFile` evaluates to `/no-such-path` — clan's sentinel for "not
  generated yet", not an error — and the runner fails to register, visible in
  `journalctl -u github-runner-gate`.
- Branch protection on `main` requiring that job: once, when a run has reported at least
  once, because GitHub will not offer a check it has never seen.

### 4. Services become clan services

- A service that needs a secret declares it as a generator, and only the hash is deployed.
  A service with its own lifecycle moves to its own flake and arrives as an input, so this
  repository keeps the machine and not the service.
- Every later service follows the same shape. That rule is what keeps `vars/` and the
  generators from drifting apart.

## Deferred on purpose

- **Backups.** Not built. The machine is reproducible from the flake; local data is not, and
  nothing here claims otherwise.
- **Whether services stay on `workstation`** if the machine is ever replaced.

## What "reached" means

The workstation builds on the runner, switches from a clean clone of this flake, and its
secrets are recoverable from `sops/escrow/` with the verification that file documents.

The gate is not the only verdict. A **council round on the commit in question must be
`satisfied`** — its exit code, never a reading of its prose — because the gate builds what
the repository asserts and the council reads what the repository does not assert.
