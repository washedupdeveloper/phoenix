_: {
  perSystem =
    {
      config,
      pkgs,
      inputs',
      ...
    }:
    {
      devshells.default = {
        packages =
          with pkgs;
          [
            nixd
            deadnix
            statix
            nixfmt
            nix-output-monitor
          ]
          ++ [
            inputs'.clan-core.packages.clan-cli
            config.treefmt.build.wrapper
            config.packages.sandbox
          ];

        devshell.startup.pre-commit.text = config.pre-commit.installationScript;

        env = [
          {
            name = "NIX_CONFIG";
            # Must list the same features as base-system's nix.settings.
            value = "experimental-features = nix-command flakes pipe-operators";
          }
        ];
      };
    };
}
