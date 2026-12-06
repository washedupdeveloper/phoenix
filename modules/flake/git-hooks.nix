{ inputs, ... }:
{
  imports = [ inputs.git-hooks.flakeModule ];

  perSystem =
    { pkgs, ... }:
    {
      pre-commit = {
        check.enable = true;
        settings = {
          excludes = [
            "flake.lock"
            "^sops/"
            "^vars/"
          ];

          hooks = {
            # The map is generated, so regenerating it is not a decision a person should have
            # to remember: this runs before the gate and rewrites `docs/` only when the
            # tracked tree no longer matches. `treefmt` repairs formatting the same way.
            architecture = {
              enable = true;
              name = "architecture";
              entry = "bin/architecture --hook";
              language = "system";
              pass_filenames = false;
              stages = [ "pre-commit" ];
            };

            treefmt.enable = true;

            # The whole gate on every commit. The `NIX_BUILD_TOP` guard is
            # load-bearing: `checks.pre-commit` runs `pre-commit run --all-files`,
            # so this hook would otherwise re-enter the gate forever. Inside a Nix
            # build the variable is set and the nested call returns immediately.
            # Do not remove it.
            flake-check = {
              enable = true;
              name = "gate";
              entry = ''
                sh -c 'if [ -n "$NIX_BUILD_TOP" ]; then exit 0; fi; command -v nix >/dev/null || { echo "nix is not on PATH -- run git from the devshell (nix develop)" >&2; exit 1; }; exec ./bin/gate'
              '';
              language = "system";
              pass_filenames = false;
              stages = [ "pre-commit" ];
            };

            # The message standard, checked where it is written rather than in review.
            commit-msg = {
              enable = true;
              name = "commit-msg";
              entry = "bin/commit-msg";
              language = "system";
              stages = [ "commit-msg" ];
            };

            check-added-large-files.enable = true;

            # Hygiene: checks that belong to the commit rather than to this
            # project. Nothing here parses phoenix's own content -- those rules are
            # unit checks in `tests/unit/`, where a failure can explain itself.
            #
            # The catalogue renames several hooks relative to pre-commit upstream,
            # and a wrong name fails with "accessed but has no value defined" rather
            # than "unknown hook". Note the plural: the hook is `mixed-line-endings`,
            # its binary is `mixed-line-ending`.
            mixed-line-endings = {
              enable = true;
              args = [ "--fix=lf" ];
            };

            trim-trailing-whitespace.enable = true;
            end-of-file-fixer.enable = true;
            check-merge-conflicts.enable = true;
            check-case-conflicts.enable = true;
            detect-private-keys.enable = true;

            deadnix = {
              enable = true;
              settings = {
                noUnderscore = true;
                edit = true;
              };
            };

            nil.enable = true;

            statix.enable = true;

            gitleaks = {
              enable = true;
              name = "gitleaks";
              entry = "${pkgs.gitleaks}/bin/gitleaks protect --verbose --redact --staged";
              pass_filenames = false;
            };

            markdownlint = {
              enable = true;
              settings.configuration = {
                MD013 = false;
              };
            };

            editorconfig-checker = {
              enable = true;
              excludes = [ "\\.md$" ];
            };
          };
        };
      };
    };
}
