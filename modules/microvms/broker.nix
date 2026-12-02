# The broker's guest: the envelope, not the service.
#
# The split is deliberate. `modules/mosquitto-broker.nix` is the service and knows nothing
# about virtualisation; this file knows nothing about mosquitto beyond which module to
# import. That is what lets the check boot this envelope while the service stays testable
# on its own -- and it is the correction to a first draft that put `microvm.mem` and
# `virtualisation.cores` in one file, where it could only ever be used by one harness.
#
# Resources are `microvm.*`, never `virtualisation.*`: the latter are the NixOS test
# driver's options, and a guest that sets them fails to evaluate with
# `The option 'virtualisation.cores' does not exist`.
{
  # The host path of the password hash -- a 0400 root file in a tmpfs, which is why it is
  # handed over as a share rather than as a path. Two mechanisms were tried, and the first
  # one failed inside this change's own check:
  #
  #   `microvm.credentialFiles` hands the file to qemu's `-fw_cfg`. The `microvm@` unit runs
  #   as user `microvm` (host module: `user = "microvm"`, `group = "kvm"`), so qemu cannot
  #   open a root-only file -- `can't load ...: Permission denied`, and the guest exits 1 in
  #   a restart loop.
  #
  #   A virtiofs share is served by `microvm-virtiofsd@`, which runs as root, so it can read
  #   the file. The guest sees that one directory, read-only.
  brokerPasswordHash,
  # The host-side port the guest's 1883 is forwarded to. An argument rather than a constant
  # so a check can bind a different one without stopping the deployed broker.
  hostPort ? 1883,
  mem ? 512,
  vcpu ? 1,
}:
_:
let
  inherit (builtins) baseNameOf dirOf;
in
{
  imports = [
    (import ../mosquitto-broker.nix {
      hashedPasswordFile = "/run/secrets/mosquitto/${baseNameOf brokerPasswordHash}";
    })
  ];

  networking.hostName = "broker";
  # qemu's user-mode network delivers the forwarded connection to the guest as an ordinary
  # packet on eth0, so the guest's own firewall filters it. Without this the host port
  # accepts and then nothing ever answers: the forward is declared, the broker is running,
  # and `mosquitto_pub` hangs until it times out. Measured -- it cost this change two days.
  networking.firewall.allowedTCPPorts = [ 1883 ];
  # Follows the host: `tests/unit` pins the machine's stateVersion and a guest that
  # disagreed with it would be a second, silent version policy.
  system.stateVersion = "26.05";

  microvm = {
    # qemu because it is the only hypervisor here that offers both user-mode networking
    # (no tap, no bridge) and a store disk. cloud-hypervisor rejects `type = "user"` with
    # an assertion, and firecracker has no 9p/virtiofs shares at all.
    hypervisor = "qemu";
    inherit mem vcpu;

    # SLIRP with a forward, not a tap: no `/dev/net/tun`, no bridge, and the host's
    # listener set gains exactly one port -- the one declared here. Measured cost: every
    # client appears to the broker as the SLIRP gateway, so per-source-IP rules are not
    # available in this shape.
    interfaces = [
      {
        type = "user";
        id = "net0";
        mac = "02:00:00:00:be:01";
      }
    ];
    forwardPorts = [
      {
        from = "host";
        host.port = hostPort;
        guest.port = 1883;
      }
    ];

    # The only persistence: mosquitto's dataDir, on its own disk image. Everything else in
    # the guest is rebuilt from the closure on every boot.
    volumes = [
      {
        image = "broker-state.img";
        mountPoint = "/var/lib/mosquitto";
        size = 64;
      }
    ];

    # The hash, and nothing else from `/run/secrets`: the source is the generator's own
    # directory, not the secrets root.
    shares = [
      {
        proto = "virtiofs";
        tag = "broker-secrets";
        source = dirOf brokerPasswordHash;
        mountPoint = "/run/secrets/mosquitto";
        readOnly = true;
      }
    ];

    # No `/nix/store` share: a prepopulated erofs store boots in 8.2 s here against 29 s
    # for the host store over 9p. The cost is that a nixpkgs bump rebuilds the image --
    # which is a service's normal upgrade, not a per-command cost.
    storeOnDisk = true;
  };

  # A fresh volume is an empty ext4 image owned by root, and mosquitto's `ExecStartPre`
  # runs as the `mosquitto` user -- it copies the password file into the data directory and
  # fails with `touch: cannot touch '/var/lib/mosquitto/passwd-0': Permission denied`,
  # which restarts five times and then gives up. The volume's owner is set once, before the
  # broker starts, and `RequiresMountsFor` is what makes "before" mean "after the mount".
  systemd.services.mosquitto-state-owner = {
    description = "Give the broker's state volume to its user";
    wantedBy = [ "multi-user.target" ];
    before = [ "mosquitto.service" ];
    unitConfig.RequiresMountsFor = "/var/lib/mosquitto";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      chown mosquitto:mosquitto /var/lib/mosquitto
      chmod 0750 /var/lib/mosquitto
    '';
  };
}
