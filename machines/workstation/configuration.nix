{
  config,
  lib,
  pkgs,
  username,
  luninet,
  ...
}:
let
  # peerName is the name luninet's peers.nix knows this machine by.
  mesh = import ../../luninet.nix {
    inherit lib luninet;
    peerName = "gandalf";
  };
in
{
  imports = [
    ../../modules/binary-cache.nix
    ../../modules/ci-runner.nix
  ];

  networking = {
    hostName = "workstation";
    # Mirrored networking supplies the address; DHCP would compete for it.
    useDHCP = false;
  };

  nixpkgs.hostPlatform = "x86_64-linux";

  programs.nix-ld.enable = true;

  # Overrides base-system's mkDefault; nh.clean below does the same with a keep-policy.
  nix.gc.automatic = false;

  # `max-jobs`/`cores` unset on purpose: the defaults mean "use the machine" and
  # `cores = 1` is a downgrade. Traps: docs/adr/0003.
  # `download-buffer-size` unset: Nix 2.33 fixed the warning at source.
  #
  # No `boot.binfmt.emulatedSystems`: one platform is declared, so nothing foreign is
  # built. Re-adding one: docs/platform-scope.md.

  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 7d --keep 4";
    flake = "/home/${username}/projects/phoenix";
  };

  # --- secrets ---------------------------------------------------------------
  #
  # One assignment per option: statix W20 counts each spelling of the key as a
  # separate definition.
  clan.core.vars.generators = {
    # The public half goes in luninet's peers.nix; the private half stays in the vars
    # store (docs/luninet.md). Regenerating breaks the registration -- a rotation, not
    # a fix.
    #   clan vars generate workstation --generator luninet
    #   clan vars get workstation luninet/pubkey
    luninet = {
      files.key = {
        # A netdev, not a service: networkd's own restart re-reads a rotated key.
        restartUnits = [ "systemd-networkd.service" ];
      };
      files.pubkey.secret = false;
      runtimeInputs = [ pkgs.wireguard-tools ];
      script = ''
        wg genkey > "$out"/key
        wg pubkey < "$out"/key > "$out"/pubkey
      '';
    };

    # The broker credential lives in the clan vars store: this generator mints it and
    # only the hash is deployed. Plaintext for the device:
    #   clan vars get workstation mosquitto-plant-monitor/plant-monitor-password
    mosquitto-plant-monitor = {
      files.plant-monitor-password.deploy = false;
      files.plant-monitor-password-hash.neededFor = "services";

      runtimeInputs = [
        pkgs.coreutils
        pkgs.mosquitto
        pkgs.xkcdpass
      ];

      script = ''
        # `-U` hashes a plaintext `user:password` file in place. The `-b` form
        # would put the secret in argv instead, where /proc/<pid>/cmdline stays
        # world-readable for the life of the process. The plaintext file is built
        # by redirection, so it never becomes an argument either. `umask` comes
        # first so that file is 0600 for the moment it exists.
        umask 077
        xkcdpass --numwords 6 --delimiter - --count 1 | tr -d "\n" > "$out"/plant-monitor-password
        { printf 'plant_monitor:'; cat "$out"/plant-monitor-password; printf '\n'; } > "$out"/plant-monitor-passwd
        mosquitto_passwd -U "$out"/plant-monitor-passwd
        cut -d: -f2 "$out"/plant-monitor-passwd > "$out"/plant-monitor-password-hash
        rm "$out"/plant-monitor-passwd
      '';
    };

    # The CI runner's token: asked for rather than written down, because a
    # registration token is minted by GitHub. `persist` keeps the answer as the secret
    # var `token`, which is what makes `--regenerate` a usable recovery path for a
    # revoked PAT -- the reasoning and the commands are in the CI section below.
    github-runner-token = {
      prompts.token = {
        description = "GitHub fine-grained PAT (Administration: read and write) for the runner";
        type = "hidden";
        persist = true;
      };

      # Regenerating the token must reach the service, or the documented recovery path
      # ("--regenerate" after a revoked PAT) leaves a runner running on the old one.
      files.token.restartUnits = [ "github-runner-gate.service" ];
    };
  };

  # Inert on WSL: nixos-wsl disables the firewall, so every listener (:22, :1883) is
  # open to whatever the host reaches, and MQTT is cleartext -- the password bounds a
  # guesser, not a passive listener. Written as an eth0 rule so forcing the unit on
  # (`systemd.services.firewall.enable = lib.mkForce true;`) is already correct.
  networking.firewall.interfaces.eth0.allowedTCPPorts = [ 1883 ];
  services = {
    # `prunePaths` replaces the nixpkgs default rather than extending it, so the
    # default entries are restated here. /mnt holds the host's 9p volumes.
    locate = {
      enable = true;
      prunePaths = [
        "/mnt"
        "/tmp"
        "/var/tmp"
        "/var/cache"
        "/var/lock"
        "/var/run"
        "/var/spool"
        "/nix/store"
        "/nix/var/log/nix"
      ];
    };

    mosquitto = {
      enable = true;
      listeners = [
        {
          port = 1883;
          users.plant_monitor = {
            hashedPasswordFile =
              config.clan.core.vars.generators.mosquitto-plant-monitor.files.plant-monitor-password-hash.path;
            acl = [ "readwrite plants/#" ];
          };
        }
      ];
    };
  };

  # --- luninet (docs/luninet.md) ------------------------------------------------
  #
  # The owner's parameters for this peer (docs/luninet.md). Two route layers, most
  # specific wins: `mesh.peers` per peer, then the hub for a peer with no
  # `selfEndpoint`.
  networking.wireguard.interfaces.asluni = {
    privateKeyFile = config.clan.core.vars.generators.luninet.files.key.path;
    mtu = 1420;
    # From the pinned peer list once the registration lands; the literal is the
    # address before it, and the only place it is written here.
    ips = if mesh.self == null then [ "172.29.83.15/32" ] else mesh.self.allowedIPs;
    peers = mesh.peers ++ [
      {
        publicKey = "oKOdqE808abkFj55UV3gvBzZtkxhIrDPfBWDSjEqPG4=";
        endpoint = "198.12.96.43:1735";
        allowedIPs = [ "172.29.64.0/18" ];
        persistentKeepalive = 25;
      }
    ];
  };

  # `useNetworkd` defaults to true once an interface is declared, which refuses
  # `postSetup` by assertion. Merge into the unit the module generates instead.
  # `~luni` is routing-only: `.luni` goes to the mesh's server, no other name does.
  systemd.network.networks."40-asluni".networkConfig = {
    DNS = [ "172.29.83.1" ];
    Domains = [ "~luni" ];
  };

  # networkd deletes every route, rule and nexthop it did not create, on every start.
  # On WSL the kernel's local-delivery rule and the mirror's iif/table rules are
  # load-bearing: losing them sends the guest's own addresses out eth0 and kills the
  # 127.0.0.1:9119 gateway, and no restart heals it because the purge re-runs at boot.
  systemd.network.config.networkConfig = {
    ManageForeignRoutes = false;
    ManageForeignRoutingPolicyRules = false;
    ManageForeignNextHops = false;
  };

  # A WSL guest: the CPU/GPU in the diagram belong to the Windows host (../../topology.nix).
  topology.self = {
    parent = "windows-host";
    guestType = "wsl";
    hardware.info = "NixOS-WSL (WSL2)";

    # The club's mesh terminates here (docs/luninet.md). No `network`: a tunnel carries
    # the peer list's prefixes and attaches to no LAN, which the network assertion now
    # allows explicitly instead of by accident.
    interfaces.asluni = {
      virtual = true;
      type = "wireguard";
    };

    # Mirrored networking: the guest's eth0 presents the host's address, so there is
    # no guest-specific address to record and the host's is a 3-hour DHCP lease
    # (../../topology.nix). The link is what the diagram needs.
    interfaces.eth0 = {
      network = "lan";
      virtual = true;
      type = "ethernet";
      gateways = [ "192.168.68.1" ];
    };

    # The extractor reads `l.address or "[::]"`, which falls back only when the
    # attribute is ABSENT; nixpkgs defaults it to null, which interpolates and breaks
    # evaluation (docs/adr/0002). `mkForce` keeps `name`, `icon` and `id` from it.
    services.mosquitto.details = lib.mkForce (
      lib.listToAttrs (
        lib.imap0 (i: l: {
          name = "listen[${toString i}]";
          value.text = "${if l.address == null then "[::]" else l.address}:${toString l.port}";
        }) config.services.mosquitto.listeners
      )
    );
  };

  # --- CI -------------------------------------------------------------------------
  #
  # The gate runs here and nowhere else: the e2e tier needs /dev/kvm, which hosted
  # runners lack, so they would skip it and report green over a smaller gate than a
  # local commit runs. Workflow `.github/workflows/gate.yml`, label `kvm`; mechanism
  # `modules/ci-runner.nix`, contract `docs/ci.md`.
  #
  # Until the token is minted its path is clan's `/no-such-path` sentinel: no service
  # starts, and the first rebuild after minting turns it on.

  # This machine's own builds over loopback; `bindAddress` is the only site fact.
  services.binary-cache = {
    enable = true;
    publicKey = "phoenix-cache-1:0xwQWgmY/VCJ84BoDnjdet31MnOAlEdAsUpRzRdxi2U==";
  };

  services.ci-runner = {
    enable =
      toString config.clan.core.vars.generators.github-runner-token.files.token.path != "/no-such-path";
    url = "https://github.com/washedupdeveloper/phoenix";
    name = "workstation-gate";
    tokenFile = config.clan.core.vars.generators.github-runner-token.files.token.path;
    labels = [ "kvm" ];
    # One job per registration; a restart replaces the one it left behind.
    ephemeral = true;
  };
}
