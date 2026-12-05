{ inputs, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    {
      # Must agree with `clan.pkgs` below, or the devshell and the clan CLI
      # disagree about allowUnfree. See docs/flake-internals.md.
      _module.args.pkgs = import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      clan.pkgs = pkgs;

      # Install with: nix profile install ~/projects/phoenix#hermes-agent
      #
      # Upstream's own seam. `extraPythonPackages` feeds the wrapper, not the
      # uv2nix venv, so only the final derivation rebuilds. The plugin is built from
      # this repo's `pkgs` because `hermes-agent` follows `nixpkgs`: that is the
      # interpreter whose site-packages the wrapper's PYTHONPATH has to reach.
      packages.hermes-agent =
        let
          plugin = pkgs.callPackage (inputs.hermes-skills.outPath + "/nix/plugin.nix") { };
        in
        inputs.hermes-agent.packages.${system}.minimal.override {
          extraPythonPackages = [ plugin ];
        };

      # The plugin on its own, built by this repo's nixpkgs. Useful for inspecting it
      # or for a machine that is not running a Nix-built agent.
      packages.hermes-harness-audit = inputs.hermes-skills.packages.${system}.harness-audit;
    };
}
