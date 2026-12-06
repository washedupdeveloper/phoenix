# The map must be read from the evaluation, not from the tree.
#
# This check is the line: any `readDir` over a repository directory, or any import of a
# repository file by path, means the picture is describing the layout instead of the
# configuration. Measured today: it does.
_: {
  perSystem =
    { pkgs, ... }:
    {
      checks.map-eval =
        pkgs.runCommand "map-eval"
          {
            nativeBuildInputs = [
              pkgs.gnugrep
              pkgs.coreutils
            ];
            generator = ../../modules/flake/architecture.nix;
          }
          ''
            mkdir -p "$out"
            hits=$(grep -nE 'readDir|\.\./\.\./clan\.nix|\.\./\.\./modules' "$generator" || true)
            if [ -n "$hits" ]; then
              echo "map-eval: the map reads the repository tree:"
              echo "$hits" | sed 's/^/  /'
              exit 1
            fi
            echo "map-eval: no directory or path reads in the generator" >"$out/result"
          '';
    };
}
