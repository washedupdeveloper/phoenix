# Running an AI agent without letting it touch your machine

Two sandboxes, one command each. Both run your code somewhere that shares nothing with
your machine, and both leave nothing behind when the command ends. Pick by how much you
trust the code.

## Point a person at this file

If you want to hand someone a working example, the three files that matter are:

| File | What it is |
| --- | --- |
| `modules/flake/sandbox-guest.nix` | **the whole configuration** — every line is an isolation constraint, ~40 lines |
| `modules/flake/vm-sandbox.nix` | how it is wired as an app and as a check |
| `bin/sandbox-vm` | the runner: one command in, its output and exit status out |

`openspec/changes/vm-sandbox/` is the reasoning — the measurements, the rejected
options, and the source critique.

## The two sandboxes

| | `sandbox-vm` | `sandbox` |
| --- | --- | --- |
| boundary | **separate kernel** (QEMU/KVM) | namespaces on your kernel |
| starts in | 38–47 s, measured | instant |
| tools available | a shell, coreutils, plus `--pkg` | bash and coreutils only |
| reach | none: no route, no DNS, no host mount | none: no network, no writable host path |
| use it for | code you do not trust | code you trust, but do not want leaving files |

Use the VM when you are letting an agent write and run code. Use the namespace sandbox
when you just want a command's mess to disappear.

## Minimal example

```bash
# a command, in a VM, with its own exit status back
nix run .#sandbox-vm -- echo hello
nix run .#sandbox-vm -- sh -c 'exit 7'; echo "exit was $?"

# give it a tool; nothing is installed at run time
nix run .#sandbox-vm -- --pkg jq -- sh -c 'echo "{\"a\":1}" | jq .a'

# the fast path, no VM
nix run .#sandbox -- python3 -c 'print("hello from a namespace")'
```

That is the whole interface. There is no daemon, no image to pull, no config file.

## What it proves, not what it claims

```console
$ nix run .#sandbox-vm -- echo hello
hello                                    # exit 0, 41 s

$ nix run .#sandbox-vm -- sh -c 'exit 7'; echo "exit was $?"
exit was 7                               # the command's status, not the VM's

$ nix run .#sandbox-vm -- --pkg jq -- sh -c 'jq --version; touch /nix/store/X || echo STORE_RO'
jq-1.8.2
STORE_RO                                 # 47 s
```

`nix build .#checks.x86_64-linux.sandbox-vm-isolation` boots the guest and asserts, in
`checks.x86_64-linux` so `nix flake check` runs it:

```console
PASS the guest is a virtual machine (kvm)
PASS no default route
PASS no outbound tcp
PASS no dns
PASS eth0 has no carrier (down)
PASS no /mnt
PASS no host home
PASS the store refused a write
PASS the store's lower layer is a virtiofs share
PASS memory is bounded (986212 kB)
PASS one cpu
PASS a second guest cannot see the first's file
```

And the wipe, for the fast path: `PASS sandbox-leaves-nothing`.

## Doing this in your own repository

The guest module is deliberately small and has no dependency on this repository. Copy
it, then:

```nix
# flake.nix
perSystem = { pkgs, ... }: {
  checks.my-sandbox = pkgs.testers.runNixOSTest {
    name = "my-sandbox";
    nodes.machine = { lib, ... }: {
      imports = [ ./sandbox-guest.nix ];
      virtualisation.memorySize = 1024;
      virtualisation.cores = 1;
      environment.systemPackages = [ pkgs.jq ];
    };
    testScript = ''
      start_all()
      machine.wait_for_unit("multi-user.target")
      machine.succeed("jq --version")
    '';
  };
};
```

`nix build .#checks.<system>.my-sandbox` boots it. That is the minimum: a guest, a
command, an assertion.

## The one thing to understand before trusting it

An exit code that goes missing must never read as success. `bin/sandbox-vm` writes the
command's status and output into the build log as markers, and **refuses with exit 2** if
either marker is absent — so a guest that fails to boot, or a driver that changes its
output, is a loud failure rather than a quiet pass.

## Devshells: the easy path

Most of the time the code needs the project's tools, not a bare shell. `--devshell`
puts the current directory's flake devshell on the sandbox PATH, so the command runs
with `jq`, `pytest`, or whatever the project declares -- and still leaves nothing.

```bash
sandbox --devshell -- pytest -q        # this flake's tools, no network, no residue
sandbox --devshell ../other -- make    # another project's devshell
```

The devshell is resolved *before* the sandbox starts, because a sandboxed process
cannot write the store. That is the same rule as `--pkg`: dependencies are resolved
up front, nothing is installed, and the run itself cannot fetch.

## Nothing survives

The property that matters most is that a run cannot leave remnants behind. It is
proven, not asserted -- `nix build .#checks.x86_64-linux.sandbox-leaves-nothing`:

- `HOME` and `TMPDIR` are pointed at **real host directories** for the run, with a
  control file in the home
- the command writes to `$HOME`, to `$TMPDIR`, and to `/tmp`
- the check asserts the host home is unchanged, the control file is intact, no write
  reached either host directory, and no scratch directory remains

`HOME` and `TMPDIR` are redirected to the sandbox's own tmpfs, so a program that
writes "to its home" or "to tmp" writes into memory that the kernel frees. The
control file is what makes the check honest: if the masking ever stops working, the
host home changes and the check fails instead of silently passing.

## What is actually unshared

Measured by comparing `/proc/self/ns` inode numbers inside the sandbox against the
host's, so this is what the kernel reports rather than what the flags imply:

| Namespace | Inside | Why it matters |
| --- | --- | --- |
| cgroup | unshared | no view of the host's cgroup tree |
| ipc | unshared | no shared memory or message queues with the host |
| mnt | unshared | **this is what makes writes fail** |
| net | unshared | loopback only |
| pid | unshared | sees only its own processes |
| user | unshared | its root is not the host's root |
| uts | unshared | its own hostname |
| time | **shared** | bubblewrap has no flag for it |

The time namespace is the exception, and it is a real one: a process inside can
compare timestamps against the host's uptime, which can hint at host activity. It
is an information leak, not an escape. Saying "every namespace" would be wrong, so
the tool does not say it.

## What this is not

- Not a defence against a kernel or QEMU escape. It is a different kernel, not a
  formally verified boundary.
- Not a side-channel boundary: memory and CPU use are visible to the host.
- Not a network policy: the guest has no route at all, so there is nothing to allow.
- Not a replacement for `nix build`, which is still the strongest boundary for anything
  expressible as a derivation.
