# The VM boundary: one guest, two consumers.
#
# `modules/flake/sandbox-guest.nix` is the whole configuration. It is used here by the
# isolation check, and by `bin/sandbox-vm` through `builtins.getFlake`, so the thing a
# test proves and the thing a user runs cannot drift apart.
#
# Why a VM and not the namespace sandbox: measured in the bubblewrap sandbox, the host's
# nix daemon socket is world-writable and reachable, so a sandboxed client could write
# the host store and make the daemon fetch from the internet *with the sandbox's network
# unshared*. It also has no `pids.max`/`memory.max`. A guest kernel removes all three.
#
# The harness is `pkgs.testers.runNixOSTest` -- the NixOS VM test infrastructure that
# numtide's nix-vm-test builds on. That tool has no NixOS target (its flake exposes only
# archlinux, debian, fedora, rocky, ubuntu), so a NixOS guest uses the layer beneath it.
_: {
  perSystem =
    { pkgs, ... }:
    {
      checks.sandbox-vm-isolation = pkgs.testers.runNixOSTest {
        name = "sandbox-vm-isolation";

        nodes.machine = {
          imports = [ ./sandbox-guest.nix ];
        };

        # A second guest from the same module: the cheapest proof that one run's state
        # is not another's.
        nodes.other = {
          imports = [ ./sandbox-guest.nix ];
        };

        testScript = ''
          start_all()
          machine.wait_for_unit("multi-user.target")
          other.wait_for_unit("multi-user.target")

          def check(label, ok):
              print(("PASS " if ok else "FAIL ") + label)
              assert ok, label

          # A separate kernel, not a namespace of the host's.
          virt = machine.succeed("systemd-detect-virt").strip()
          check("the guest is a virtual machine (%s)" % virt, virt in ("kvm", "qemu"))

          # No path off the machine.
          route = machine.succeed("grep -c '^00000000' /proc/net/route || true").strip()
          check("no default route", route == "0")

          rc, _ = machine.execute("timeout 5 bash -c 'exec 3<>/dev/tcp/1.1.1.1/443'")
          check("no outbound tcp", rc != 0)

          rc, _ = machine.execute("getent hosts cache.nixos.org")
          check("no dns", rc != 0)

          # The leftover interface is inert: no carrier.
          state = machine.succeed("cat /sys/class/net/eth0/operstate").strip()
          check("eth0 has no carrier (%s)" % state, state == "down")

          # No host filesystem.
          check("no /mnt", machine.execute("test -d /mnt")[0] != 0)
          check("no host home", machine.execute("test -e /home/nixolotl")[0] != 0)

          # A read-only store.
          # The behavioural assertion is the proof; the mount string is an
          # implementation detail that moves between nixpkgs versions. The guest carries
          # two `/nix/store` mounts -- a writable overlay whose upper layer is on the
          # VM's own ephemeral disk, and the read-only remount NixOS applies later -- so
          # picking "the" mount by position is how this check first failed while the
          # store was in fact refusing writes.
          check("the store refused a write", machine.execute("touch /nix/store/PROBE")[0] != 0)
          mounts = machine.succeed("cat /proc/mounts").strip()
          check("the store's lower layer is a virtiofs share",
                "nix-store /nix/.ro-store virtiofs" in mounts)

          # Bounded resources, matching the module.
          mem = int(machine.succeed("awk '/^MemTotal:/ {print $2}' /proc/meminfo").strip())
          check("memory is bounded (%d kB)" % mem, mem < 1100 * 1024)
          check("one cpu", machine.succeed("nproc").strip() == "1")

          # One run's state is not another's.
          machine.succeed("echo leak > /root/probe")
          check("a second guest cannot see the first's file",
                other.execute("test -e /root/probe")[0] != 0)
        '';
      };
    };
}
