{
  description = "My ever-changing immutable homelab";

  inputs = {
    nixpkgs.follows = "clan-core/nixpkgs";
    clan-core = {
      url = "git+https://git.clan.lol/clan/clan-core";
      inputs.flake-parts.follows = "flake-parts";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "clan-core/nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "clan-core/nixpkgs";
    };
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    devshell = {
      url = "github:numtide/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "clan-core/nixpkgs";
    };
    nix-topology = {
      url = "github:oddlama/nix-topology";
      inputs.nixpkgs.follows = "clan-core/nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };

    # Tracks upstream `main`, so `nix flake update hermes-agent` is the whole upgrade.
    # The lock still pins a commit — the branch moves only when that command runs — so a
    # rebuild never picks up a new agent on its own.
    #
    # `nixpkgs` is followed deliberately. clan-core's nixpkgs input IS the
    # nixpkgs-unstable channel, so following it builds the agent, its uv2nix venv and
    # its runtime tools (python, ripgrep, ffmpeg) with the machine's own nixpkgs instead
    # of the snapshot this rev happened to lock. Cost: the venv is rebuilt, because the
    # derivation no longer matches anything in the binary cache. See
    # docs/flake-internals.md.
    hermes-agent = {
      url = "github:NousResearch/hermes-agent/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Supplies the overlay and `packages.harness-audit`.
    hermes-skills.url = "github:washedupdeveloper/hermes-skills";

    # The review gate is declared here like every other tool: the lock pins
    # the build, and `nix flake update agentic-council` is the upgrade.
    agentic-council = {
      url = "github:washedupdeveloper/agentic-council";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # luninet: a WireGuard mesh run by the computer-club. Only its DATA is read --
    # `peers.nix` and the generated `inventory.json` -- so its nixpkgs input stays
    # unfetched and nothing from it is built. Pinned by the lock like every other input;
    # `nix flake update luninet` is how a newly-registered peer reaches this machine.
    # Join procedure and blast radius: docs/luninet.md.
    luninet.url = "github:the-computer-club/luninet";

    # Runs a service in a NixOS guest of its own (docs/services.md,
    # openspec/specs/service-isolation/spec.md). It follows this flake's nixpkgs so the
    # guest is built from the same package set as the host -- the consequence being
    # that a nixpkgs bump moves both, and a guest rebuild is a host rebuild's cost.
    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.clan-core.flakeModules.default
        inputs.devshell.flakeModule
        inputs.nix-topology.flakeModule
        ./modules/flake/nix-topology.nix
        ./modules/flake/git-hooks.nix
        ./modules/flake/treefmt.nix
        ./modules/flake/devshell.nix
        ./modules/flake/packages.nix
        ./modules/flake/checks.nix
        ./modules/flake/tests.nix
        ./modules/flake/atomvm.nix
        ./modules/flake/runner.nix
        ./modules/flake/openspec.nix
        ./modules/flake/sandbox.nix
        ./modules/flake/sandbox-checks.nix
        ./modules/flake/vm-sandbox.nix
        ./modules/flake/service-isolation-check.nix
      ];

      # One system, because one platform is targeted. A system must be declared here
      # before a machine or a template can claim it (`test_every_machine_runs_on_a_declared_system`),
      # and the reverse check fails a declared system that nothing aims at, so this list
      # and the templates move together.
      #
      # Closing a platform removes its whole cost, not just this line: see
      # docs/platform-scope.md for what a close took with it and how to restore one.
      systems = [
        "x86_64-linux"
      ];

      clan = {
        imports = [
          (import ./clan.nix {
            inherit inputs;
            # Resolved here rather than in clan.nix: an aspect needs no context
            # from this flake beyond what is passed to it.
            aspects = [
              ((import ./modules/aspects.nix).resolve "nix-housekeeping" {
                flake = "/home/nixolotl/projects/phoenix";
              })
            ];
          })
        ];
        specialArgs = {
          # Global, not per machine: one account exists, every machine carries it, and
          # `base-system` plus the home-manager importer both read it. A per-machine
          # `machines.<name>._module.args.username` would be a second home for one fact
          # -- and one more line to write when a machine is added.
          username = "nixolotl";
          homeManagerModule = inputs.home-manager.nixosModules.home-manager;
          nixosWslModule = inputs.nixos-wsl.nixosModules.default;
          # A mesh peer list is data rather than a module: the machine reads
          # `peers.nix` and `inventory.json` through `luninet.nix` (docs/luninet.md).
          inherit (inputs) luninet;
          # The review gate, declared as an input so the lock pins the build.
          inherit (inputs) agentic-council;
          # The hypervisor module: a machine's own imports cannot see `inputs`,
          # so the tree arrives the same way every other input does.
          inherit (inputs) microvm;
        };
      };

    };

  # Must stay literal: nix reads nixConfig before evaluating anything else, and
  # rejects a `let`-bound value with "expected a set but got a thunk".
  #
  # `extra-experimental-features` enables `|>` for imported modules but not for
  # flake.nix itself, which is parsed before nixConfig is read -- a bare `nix` with
  # no config still needs the feature in nix.conf (docs/experimental-features.md).
  nixConfig = {
    extra-experimental-features = [ "pipe-operators" ];
    extra-substituters = [
      "https://nix-community.cachix.org/"
      "https://pre-commit-hooks.cachix.org/"
      "https://numtide.cachix.org"
      "https://cache.clan.lol"
      "https://microvm.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "pre-commit-hooks.cachix.org-1:Pkk3Panw5AW24TOv6kz3PvLhlH8puAsJTBbOPmBo7Rc="
      "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigGmycPPE="
      "cache.clan.lol-1:3KztgSAB5R1M+Dz7vzkBGzXdodizbgLXGXKXlcQLA28="
      "microvm.cachix.org-1:oXnBc6hRE3eX5rSYdRyMYXnfzcCxC7yKPTbZXALsqys="
    ];
  };
}
