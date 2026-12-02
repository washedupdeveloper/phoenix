# The declared half of `openspec/specs/service-isolation/spec.md`.
#
# These are the claims that need no kernel: one volume at the service's data directory, one
# forward, one user-mode interface, one credential share, and a guest password path derived
# from the host path it was given rather than baked into the closure.
#
# The envelope is evaluated here directly instead of read out of the machine, deliberately.
# The machine does not declare the guest yet -- the runtime proof (`scripts/proof-service-vm.sh`)
# does not pass, and wiring a guest that does not serve would take the broker off the host on
# the next `nh os switch`. Evaluating the module keeps its shape under the gate while the
# machine keeps working.
#
# The runtime half (the guest boots, answers, refuses a bad password, enforces its ACL and
# keeps retained state across a restart) is the proof script. Booting this guest inside a
# `runNixOSTest` node was tried and rejected on measurement: three virtualisation layers, the
# guest never finds its store disk (`Timed out waiting for device /dev/disk/by-label/nix-store`),
# and the run is about ten times slower than wall clock.
{ inputs, lib, ... }:
let
  # The host path a real machine passes: a root-only file inside the clan vars store. The
  # guest must see it under its own mount and must never see the store path itself.
  hostHash = "/run/secrets/vars/per-machine/workstation/mosquitto-plant-monitor/plant-monitor-password-hash";

  guest =
    (inputs.nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        inputs.microvm.nixosModules.microvm
        (import ../microvms/broker.nix { brokerPasswordHash = hostHash; })
      ];
    }).config;

  inherit (builtins) head;
  listener = head guest.services.mosquitto.listeners;

  declared = [
    {
      ok = builtins.length guest.microvm.volumes == 1;
      msg = "the guest must declare exactly one volume";
    }
    {
      ok = (head guest.microvm.volumes).mountPoint == "/var/lib/mosquitto";
      msg = "the volume must be mounted at mosquitto's dataDir";
    }
    {
      ok = builtins.length guest.microvm.forwardPorts == 1;
      msg = "the guest must declare exactly one port forward";
    }
    {
      ok = (head guest.microvm.forwardPorts).guest.port == 1883;
      msg = "the forward must target the broker's port";
    }
    {
      ok =
        builtins.length guest.microvm.interfaces == 1 && (head guest.microvm.interfaces).type == "user";
      msg = "the guest must declare exactly one user-mode interface (no tap, no bridge)";
    }
    {
      ok = builtins.length guest.microvm.shares == 1;
      msg = "the guest must declare exactly one share (the credential)";
    }
    {
      ok = (head guest.microvm.shares).readOnly;
      msg = "the credential share must be read-only";
    }
    {
      ok =
        listener.users.plant_monitor.hashedPasswordFile
        == "/run/secrets/mosquitto/plant-monitor-password-hash";
      msg = "the guest must read the hash from its own mount, named after the host file";
    }
    {
      ok = listener.users.plant_monitor.acl != [ ];
      msg = "the plant_monitor account must carry an ACL";
    }
  ];

  failed = builtins.filter (c: !c.ok) declared;
in
{
  perSystem =
    { pkgs, ... }:
    {
      checks.service-isolation =
        if failed != [ ] then
          throw "service-isolation: ${lib.concatStringsSep "; " (map (c: c.msg) failed)}"
        else
          pkgs.runCommand "service-isolation" { } ''
            echo "declared: 1 volume at /var/lib/mosquitto, 1 forward to 1883, 1 user interface"
            echo "credential: ${listener.users.plant_monitor.hashedPasswordFile} (read-only share)"
            touch $out
          '';
    };
}
