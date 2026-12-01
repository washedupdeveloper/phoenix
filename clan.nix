{
  inputs,
  aspects ? [ ],
}:
{
  meta = {
    name = "phoenix";
    domain = "lab";
    description = "My ever-changing immutable homelab";
  };

  # Locally-authored modules. `module.input = "self"` is required: a null input
  # resolves to clan-core, not to local modules.
  modules."base-system" = ./modules/clanServices/base-system;
  modules."wsl" = ./modules/clanServices/wsl;

  # Machine skeletons. The `.#` is load-bearing: a bare name selects clan's builtin
  # templates, and the failure reads as a missing template rather than a missing prefix.
  # A template is a plain directory copy -- clan substitutes nothing in one -- which is
  # why it states the platform and the topology stub a hand-copied file forgets.
  templates.machine = {
    bare-metal-x86 = {
      description = "x86_64 bare metal: platform, systemd-boot, hostname from the machine name, topology stub.";
      path = ./templates/machine/bare-metal-x86;
    };
  };

  # Tags are the targeting mechanism: `all` carries the account, the dotfiles,
  # sshd-with-certs, base-system and the topology importer -- a machine with no tags
  # gets none of them.
  inventory.machines = {
    workstation = {
      tags = [
        "all"
        "workstation"
        "wsl"
      ];
    };
  };

  # Docs: https://clan.lol/docs/26.05/services/definition
  inventory.instances = {
    # Docs: https://clan.lol/docs/26.05/services/official/sshd
    sshd-with-certs = {
      module.name = "sshd";
      module.input = "clan-core";
      roles = {
        server = {
          tags = [ "all" ];
          settings = {
            authorizedKeys = {
              "admin-machine-1" =
                "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJBCMD78tzMBKjffq9l65ho/6SDUrZu2gXeA6EpU5U/l 31986015+washedupdeveloper@users.noreply.github.com";
              "nixolotl" =
                "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINhTgCNuk6WYCrN0Sl0ViGe7cpPofT2ECwUYQ0uQ5zLm nixolotl@proton.me";
            };
          };
        };
        client = {
          tags = [ "all" ];
          settings = { };
        };
      };
    };

    # Docs: https://clan.lol/docs/26.05/services/official/users
    user-root = {
      module.name = "users";
      module.input = "clan-core";
      roles.default.tags.all = { };
      roles.default.settings = {
        user = "root";
        prompt = true;
      };
    };

    user-nixolotl = {
      module.name = "users";
      module.input = "clan-core";
      # Tag-driven, so no machine can be configured everywhere else and still have
      # no login.
      roles.default.tags.all = { };
      roles.default.settings = {
        user = "nixolotl";
        groups = [
          "wheel"
          "networkmanager"
          "video"
          "input"
          "dialout"
        ];
        prompt = true;
      };
    };

    # Spelled out: instance names appear in `clan vars` paths and deploy output.
    home-manager = {
      module.name = "importer";
      module.input = "clan-core";
      roles.default.tags.all = { };
      roles.default.extraModules = [ ./modules/home/default.nix ];
    };

    # Aspects: modules written without a machine, resolved per machine. Same
    # seam as home-manager and topology -- `extraModules`, not a new one, and
    # no change to clan-core.
    aspects = {
      module.name = "importer";
      module.input = "clan-core";
      roles.default.tags.all = { };
      roles.default.extraModules = aspects;
    };

    base-system = {
      module.name = "base-system";
      module.input = "self";
      roles.default.tags.all = { };
    };

    wsl = {
      module.name = "wsl";
      module.input = "self";
      roles.default.tags.wsl = { };
    };

    topology = {
      module.name = "importer";
      module.input = "clan-core";
      roles.default.tags.all = { };
      roles.default.extraModules = [ inputs.nix-topology.nixosModules.default ];
    };

    # Docs: https://clan.lol/docs/26.05/services/official/mycelium
    #
    # The overlay. Every machine gets an address derived from a key this generator
    # mints, so machines are reachable by that address without anything being exposed
    # to the internet. `peer` is the only role, on `all`: a new machine joins by
    # construction rather than by remembering a tag.
    #
    # The firewall stays open (clan's default), which is why TCP 9651 and UDP
    # 9650/9651 are declared in the `ports` unit group.
    mycelium = {
      module.name = "mycelium";
      module.input = "clan-core";
      roles.peer.tags.all = { };
    };

    # Docs: https://clan.lol/docs/26.05/services/official/zerotier
    # Requires a controller machine deployed first.
    # zerotier = {
    #   roles.controller.machines.vps-controller = { };
    #   roles.peer.tags.all = { };
    # };

    # Docs: https://clan.lol/docs/26.05/services/official/tor
    # Parked: not deployed yet.
    # tor = {
    #   roles.server.tags.all = { };
    # };
  };
}
