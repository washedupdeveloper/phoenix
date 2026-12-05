# What plugs into what, computed rather than drawn.
#
# `topology.nix` earns its place because nix-topology renders the picture from the evaluated
# model; an architecture diagram kept by hand is prose in SVG and is true until the next move.
# So this file derives the map from the two things that already exist -- `clan.nix`, which
# says what a machine opts into, and the tree itself -- and asserts, in the same derivation,
# that every domain and every machine reached the page.
{ inputs, ... }:
{
  perSystem =
    { pkgs, lib, ... }:
    let
      # The repository's own declaration, imported directly: this is what the repo says about
      # its clan, not clan's interpretation of it.
      clan = import ../../clan.nix { inherit inputs; };
      inherit (clan) inventory;

      dirs = path: lib.filterAttrs (_: t: t == "directory") (builtins.readDir path);

      nixFiles =
        path:
        lib.attrNames (
          lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".nix" n) (builtins.readDir path)
        );

      machines = lib.attrNames (dirs ../../machines);
      services = lib.attrNames (dirs ../../modules/clanServices);
      homeFiles = lib.subtractLists [ "default.nix" ] (nixFiles ../../modules/home);
      flakeFiles = nixFiles ../../modules/flake;

      # Mermaid node ids: letters, digits and underscore only.
      id = s: builtins.replaceStrings [ "/" "." "-" " " ] [ "_" "_" "_" "_" ] s;

      # clan accepts three tag spellings -- `[ "x" ]`, `tags.x = { }`, `machines.<n> = { }`
      # -- so normalise before reading them, as the unit tests do.
      tagNames =
        tags:
        if builtins.isList tags then
          tags
        else if builtins.isAttrs tags then
          builtins.attrNames tags
        else
          [ ];

      machineTags = name: tagNames (inventory.machines.${name}.tags or { });

      # Every instance, with the tags that select it and the machines those tags reach.
      instances = lib.mapAttrsToList (
        name: instance:
        let
          roles = lib.attrValues (instance.roles or { });
          tags = lib.unique (lib.concatMap (r: tagNames (r.tags or { })) roles);
          # Membership is the tag, not a list: a machine that carries the tag is reached by
          # construction, which is what makes an edge in the map the same fact as a deploy.
          machinesOf = lib.unique (
            lib.concatMap (tag: lib.filter (m: lib.elem tag (machineTags m)) machines) tags
          );
        in
        {
          inherit name tags machinesOf;
          module = instance.module.name;
        }
      ) (inventory.instances or { });

      # Local services plus the clan-core ones the inventory instantiates: an edge whose
      # source was never declared draws an unnamed box, and a map with anonymous boxes has
      # already stopped explaining itself.
      serviceNodes = lib.unique (services ++ map (i: i.module) instances);

      subgraph = sid: label: nodes: ''
        subgraph ${sid}["${label}"]
        ${lib.concatMapStrings (n: "  ${id n}[\"${n}\"]\n") nodes}  end
      '';

      edges = lib.concatMapStrings (
        i: lib.concatMapStrings (m: "  ${id i.module} -->|\"${i.name}\"| ${id m}\n") i.machinesOf
      ) instances;

      row =
        path: axis: rule: entries:
        "| `${path}` | ${axis} | ${rule} | ${toString (builtins.length entries)} | ${
          lib.concatStringsSep ", " (lib.map (e: "`${e}`") entries)
        } |";

      table = lib.concatStringsSep "\n" [
        (row "modules/flake/" "once per system" "R3" flakeFiles)
        (row "modules/clanServices/" "per machine set" "R4" serviceNodes)
        (row "modules/home/" "per user" "R6" homeFiles)
        (row "machines/" "per machine" "R5" machines)
      ];

      md = ''
        # Architecture

        Derived by `nix build .#architecture` from `clan.nix` and the tree, and asserted by
        `checks.architecture`. Do not edit it: a map that is written by hand is true until the
        next move.

        ```mermaid
        graph LR
        ${subgraph "flake" "modules/flake — ${toString (builtins.length flakeFiles)} files, once per system"
          flakeFiles
        }
        ${subgraph "services"
          "modules/clanServices — ${toString (builtins.length serviceNodes)} services, per machine set"
          serviceNodes
        }
        ${subgraph "home" "modules/home — ${toString (builtins.length homeFiles)} files, per user"
          homeFiles
        }
        ${subgraph "machines" "machines — ${toString (builtins.length machines)}" machines}
        ${edges}```

        | Domain | Audience | Kept there by | Files | Contents |
        | --- | --- | --- | --- | --- |
        ${table}

        ## What the edges mean

        An edge runs from a clan service to each machine whose tags select it, labelled with the
        instance name. It is read from `clan.nix`: the tag decides the target, so a service that
        reaches nothing draws nothing.

        ## The rules behind the columns

        `checks.shape` enforces the placement and fails the gate naming the file:

        - **R1** only `flake.nix`, `clan.nix` and `topology.nix` sit at the root.
        - **R2** every `.nix` file is referenced by another one.
        - **R3** `modules/flake/` names no machine; it is evaluated once, for all of them.
        - **R4** a clan service does not reach into another.
        - **R5** one machine does not reach into another.
        - **R6** every `modules/home/*.nix` is imported by `modules/home/default.nix`.
      '';

      json = builtins.toJSON {
        inherit
          machines
          services
          serviceNodes
          homeFiles
          flakeFiles
          instances
          ;
      };

      expected = lib.concatStringsSep " " (machines ++ serviceNodes ++ flakeFiles ++ homeFiles);

      arch =
        pkgs.runCommand "architecture"
          {
            nativeBuildInputs = [
              pkgs.gnugrep
              pkgs.coreutils
            ];
            md = builtins.toFile "architecture.md" md;
            jsonFile = builtins.toFile "architecture.json" json;
            inherit expected;
          }
          ''
            mkdir -p "$out"
            cp "$md" "$out/architecture.md"
            cp "$jsonFile" "$out/architecture.json"

            # A map that has gone blind is worse than none, so the writer proves its own
            # coverage: every domain entry must appear as a node.
            missing=0
            for n in $expected; do
              if ! grep -qF -- "\"$n\"" "$out/architecture.md"; then
                echo "architecture: $n has no node in the map"
                missing=1
              fi
            done
            [ "$missing" -eq 0 ] || exit 1
            echo "architecture: $(echo $expected | wc -w) nodes"
          '';
    in
    {
      packages.architecture = arch;

      # The page in the tree must be what the generator produces. A separate derivation from
      # the package, so the package can bootstrap a page that does not exist yet.
      checks.architecture =
        pkgs.runCommand "architecture-check"
          {
            nativeBuildInputs = [ pkgs.diffutils ];
            inherit arch;
            committed = ../../docs/architecture.md;
          }
          ''
            if ! cmp -s "$arch/architecture.md" "$committed"; then
              echo "architecture: docs/architecture.md is stale"
              echo "  nix build .#architecture && cp result/architecture.md docs/architecture.md"
              exit 1
            fi
            touch $out
          '';
    };
}
