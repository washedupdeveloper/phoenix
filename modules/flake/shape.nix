# Where a file may live, as a check rather than a paragraph.
#
# The layout has one axis -- the audience -- and four answers: `modules/flake/` is evaluated
# once per system, `modules/clanServices/` once per machine set, `modules/home/` per user,
# `machines/<name>/` per machine. A rule that only a reviewer can enforce is the state this
# repository was in before this file: two violations had already survived it. So each rule
# fails here, by name, on the tracked tree -- which is exactly what is published.
_: {
  perSystem =
    { pkgs, ... }:
    {
      checks.shape =
        pkgs.runCommand "shape"
          {
            nativeBuildInputs = [
              pkgs.gnugrep
              pkgs.findutils
              pkgs.coreutils
            ];
            src = ../..;
          }
          ''
            cd "$src"
            # stdenv runs build commands with -e; this one collects every violation
            # instead, so a grep that finds nothing must not end the build before it
            # reports.
            set +e
            fail=0
            note() { echo "shape: $*"; fail=1; }

            mapfile -t all < <(find . -name '*.nix' -not -path './.git/*' | sed 's|^\./||')
            count=''${#all[@]}
            # A check that examined nothing must not report success: the failure this
            # repository has already met once is a green gate over an empty set.
            if [ "$count" -eq 0 ]; then
              echo "shape: examined no files -- refusing to pass"
              exit 1
            fi

            # R1. The root holds entry points and nothing else.
            for f in *.nix; do
              case "$f" in
                flake.nix | clan.nix | topology.nix) ;;
                *) note "R1 $f sits at the root; only flake.nix, clan.nix and topology.nix may" ;;
              esac
            done

            # R2. Every file is referenced by another one. An entry point is referenced by
            # definition; a `default.nix` is reached through its directory, which is how
            # clan names a local service.
            for f in "''${all[@]}"; do
              case "$f" in flake.nix | clan.nix) continue ;; esac
              base=$(basename "$f")
              refs=$(grep -rlF --include='*.nix' -- "$base" . 2>/dev/null | grep -vx "./$f" | wc -l || true)
              if [ "$refs" -eq 0 ] && [ "$base" = default.nix ]; then
                dir=$(dirname "$f")
                refs=$(grep -rlF --include='*.nix' -- "$dir" . 2>/dev/null | grep -vx "./$f" | wc -l || true)
              fi
              if [ "$refs" -eq 0 ]; then
                note "R2 $f is referenced by no other file"
              fi
            done

            # R3. A per-system module must not know a machine: it is evaluated once, for
            # every machine at the same time.
            for m in $(ls machines); do
              hits=$(grep -rlF -- "''${m}" modules/flake 2>/dev/null || true)
              if [ -n "$hits" ]; then
                note "R3 $(echo "$hits" | tr '\n' ' ')name the machine '$m'"
              fi
            done

            # R4. A clan service is self-contained: another service's path is a different
            # module with a different audience.
            for svc in $(ls modules/clanServices); do
              for other in $(ls modules/clanServices); do
                [ "$svc" = "$other" ] && continue
                if grep -rqF -- "clanServices/$other" "modules/clanServices/$svc" 2>/dev/null; then
                  note "R4 modules/clanServices/$svc reaches into $other"
                fi
              done
            done

            # R5. One machine may not import another's files.
            for m in $(ls machines); do
              for other in $(ls machines); do
                [ "$m" = "$other" ] && continue
                if grep -rqF -- "machines/$other" "machines/$m" 2>/dev/null; then
                  note "R5 machines/$m reaches into $other"
                fi
              done
            done

            # R6. The user axis has one seam: default.nix.
            for f in modules/home/*.nix; do
              base=$(basename "$f")
              [ "$base" = default.nix ] && continue
              if ! grep -qF -- "./$base" modules/home/default.nix; then
                note "R6 $f is not imported by modules/home/default.nix"
              fi
            done

            if [ "$fail" -ne 0 ]; then
              echo "shape: the tree breaks the layout rules above"
              exit 1
            fi
            mkdir -p "$out"
            echo "shape: ''${count} files, every rule holds" | tee "$out/shape"
          '';
    };
}
