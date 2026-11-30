# Running an AI agent without letting it touch your machine

One command. It runs your code in a place that shares almost nothing with your machine,
and leaves nothing behind when the command ends.

## Point a person at this file

The files that matter:

| File | What it is |
| --- | --- |
| `bin/sandbox` | the runner, and the only thing you invoke |
| `modules/flake/sandbox.nix` | how it is packaged: `runtimeInputs`, the app output |
| `modules/flake/sandbox-checks.nix` | the checks that prove it, run by `nix flake check` |

## What you run

```bash
sandbox -- python3 script.py           # no network, no writes survive
sandbox --devshell -- pytest -q        # this project's tools, still no residue
sandbox --pkg jq -- sh -c 'jq .a'      # a declared dependency
sandbox --worktree . -- make           # build in-tree; the changes vanish
```

`nix run .#sandbox -- <cmd>` is the same thing without the wrapper on your PATH.

## What it guarantees, and what it does not

- Writes to `$HOME`, `$TMPDIR`, `/tmp`, `/etc` and `/nix/store` do not reach the host.
  `HOME` and `TMPDIR` point at the sandbox's own tmpfs, so a program that writes "to
  its home" writes into memory the kernel frees.
- The network is absent unless `--share-net`.
- The process tree, hostname and user namespace are its own.

It is a **cleanliness boundary with real isolation properties**, not a defence against a
kernel escape: bubblewrap shares your kernel, and the *time* namespace stays shared, so a
process inside can compare timestamps against the host's uptime. `## What is actually
unshared` below is the measured list.

`nix build` remains the strongest boundary for anything expressible as a derivation.

## What it proves, not what it claims

`nix build .#checks.x86_64-linux.sandbox-leaves-nothing` points `HOME` and `TMPDIR` at
real host directories with a control file, writes to `$HOME`, `$TMPDIR` and `/tmp` from
inside, then asserts the host home is unchanged and no scratch remains. The control file
is what keeps it honest: if the masking ever stopped working the host home would change
and the check would fail instead of passing on a no-op.

`bash scripts/proof-sandbox.sh` runs the wider battery -- exit status, overlay discards,
network, devshell PATH, a killed run, refusals -- and exits with the number of failures.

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

This is the pattern the NixOS VM check in this repository uses. The VM *runner* -- a
command in, its status out -- is not shipped: see `openspec/changes/vm-sandbox/` for the
design, the measurements, and the transport that does not yet work.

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
