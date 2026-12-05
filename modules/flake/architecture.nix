# What plugs into what, computed rather than drawn.
#
# `topology.nix` earns its place because nix-topology renders the picture from the evaluated
# model; an architecture diagram kept by hand is prose in SVG and is true until the next move.
# So this file derives the map from the two things that already exist -- `clan.nix`, which
# says what a machine opts into, and the tree itself -- and asserts, in the same derivation,
# that every domain and every machine reached the page. The map is the check.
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

      subgraph = sid: label: nodes: ''
        subgraph ${sid}["${label}"]
        ${lib.concatMapStrings (n: "  ${id n}[\"${n}\"]\n") nodes}  end
      '';

      edges = lib.concatMapStrings (
        i: lib.concatMapStrings (m: "  ${id i.module} -->|\"${i.name}\"| ${id m}\n") i.machinesOf
      ) instances;

      row =
        path: axis: entries:
        "| `${path}` | ${axis} | ${toString (builtins.length entries)} | ${
          lib.concatStringsSep ", " (lib.map (e: "`${e}`") entries)
        } |";

      table = lib.concatStringsSep "\n" [
        (row "modules/flake/" "once per system" flakeFiles)
        (row "modules/clanServices/" "per machine set" services)
        (row "modules/home/" "per user" homeFiles)
        (row "machines/" "per machine" machines)
      ];

      md = ''
        # Architecture

        Derived by `nix build .#architecture` from `clan.nix` and the tree, and asserted by
        `checks.architecture` in the same derivation. Do not edit it: a map that is written by
        hand is true until the next move.

        ```mermaid
        graph LR
        ${subgraph "flake" "modules/flake — once per system" flakeFiles}
        ${subgraph "services" "modules/clanServices — per machine set" services}
        ${subgraph "home" "modules/home — per user" homeFiles}
        ${subgraph "machines" "machines — one each" machines}
        ${edges}```

        | Domain | Axis | Files | Contents |
        | --- | --- | --- | --- |
        ${table}

        ## What the edges mean

        An edge runs from a clan service to each machine whose tags select it, labelled with the
        instance name. It is read from `clan.nix`: the tag decides the target, so a service that
        reaches nothing draws nothing.
      '';

      json = builtins.toJSON {
        inherit
          machines
          services
          homeFiles
          flakeFiles
          instances
          ;
      };

      arch =
        pkgs.runCommand "architecture"
          {
            nativeBuildInputs = [
              pkgs.gnugrep
              pkgs.coreutils
            ];
            md = builtins.toFile "architecture.md" md;
            jsonFile = builtins.toFile "architecture.json" json;
            expected = lib.concatStringsSep " " (machines ++ services ++ flakeFiles ++ homeFiles);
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
      # The map and the check are the same derivation: there is nothing to keep in step.
      checks.architecture = arch;
    };
}
