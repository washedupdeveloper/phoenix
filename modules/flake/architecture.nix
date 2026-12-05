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

      # ---- the picture ---------------------------------------------------------
      # Same data as the page, drawn as SVG. Columns follow the reading order of the page
      # (flake, home, services, machines) so an edge from a service to a machine never
      # crosses another domain's column. The machine is centred against the services, and
      # each edge lands on its own point of the box so six lines do not become one.
      nodeH = 26;
      serviceH = 36;
      rowH = 34;
      colW = 210;
      colX = {
        flake = 24;
        home = 270;
        services = 516;
        machines = 812;
      };
      headerY = 62;
      firstRow = 88;
      svgWidth = 1060;
      svgHeight = firstRow + 16 * rowH + 56;

      indexOf =
        names:
        lib.listToAttrs (
          lib.imap0 (i: n: {
            name = n;
            value = i;
          }) names
        );
      flakeIdx = indexOf flakeFiles;
      serviceIdx = indexOf serviceNodes;
      homeIdx = indexOf homeFiles;

      rowY = idx: firstRow + idx * rowH;

      # The machine sits against the middle of the services column, so the fan is even.
      machineY = firstRow + ((builtins.length serviceNodes - 1) * rowH) / 2;

      # `instanceOf` finds the instance a module name belongs to, so a box can show both:
      # the module is what the repo owns, the instance is what clan selects by tag.
      instanceOf =
        module:
        let
          hit = lib.filter (i: i.module == module) instances;
        in
        if hit == [ ] then null else (builtins.head hit).name;

      box = col: idx: label: fill: stroke: text: ''
        <rect x="${toString colX.${col}}" y="${toString (rowY idx)}" width="${toString colW}" height="${toString nodeH}" rx="6" fill="${fill}" stroke="${stroke}" stroke-width="1.5"/>
        <text x="${toString (colX.${col} + 12)}" y="${toString (rowY idx + 17)}" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="13" fill="${text}">${label}</text>
      '';

      serviceBox =
        idx: module:
        let
          inst = instanceOf module;
        in
        ''
          <rect x="${toString colX.services}" y="${toString (rowY idx)}" width="${toString colW}" height="${toString serviceH}" rx="6" fill="#eff6ff" stroke="#bfdbfe" stroke-width="1.5"/>
          <text x="${toString (colX.services + 12)}" y="${toString (rowY idx + 15)}" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="13" fill="#0f172a">${module}</text>
          ${
            if inst == null then
              ""
            else
              ''<text x="${toString (colX.services + 12)}" y="${toString (rowY idx + 29)}" font-family="ui-monospace, SFMono-Regular, monospace" font-size="10" fill="#64748b">${inst}</text>''
          }
        '';

      header = col: label: ''
        <text x="${toString colX.${col}}" y="${toString headerY}" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="12" font-weight="600" fill="#64748b" letter-spacing="0.06em">${label}</text>
      '';

      edge =
        k: i: _m:
        let
          x1 = colX.services + colW;
          y1 = rowY serviceIdx.${i.module} + serviceH / 2;
          x2 = colX.machines - 2;
          # Six edges, six landing points across the 26 px of the machine box.
          y2 = machineY + 8 + k * 8;
        in
        ''
          <path d="M ${toString x1} ${toString y1} C ${toString (x1 + 90)} ${toString y1}, ${toString (x2 - 90)} ${toString y2}, ${toString x2} ${toString y2}" fill="none" stroke="#94a3b8" stroke-width="1.5" marker-end="url(#arrow)"/>
        '';

      edgesSvg = lib.concatStringsSep "" (
        lib.concatMap (e: map (m: edge e.k e.i m) e.i.machinesOf) (
          lib.imap0 (k: i: { inherit k i; }) instances
        )
      );

      legendY = svgHeight - 32;
      legend = ''
        <rect x="24" y="${toString (legendY - 10)}" width="12" height="12" rx="3" fill="#f8fafc" stroke="#cbd5e1" stroke-width="1.5"/>
        <text x="42" y="${toString legendY}" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="11" fill="#64748b">module file</text>
        <rect x="130" y="${toString (legendY - 10)}" width="12" height="12" rx="3" fill="#eff6ff" stroke="#bfdbfe" stroke-width="1.5"/>
        <text x="264" y="${toString legendY}" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="11" fill="#64748b">clan service (module · instance)</text>
        <rect x="464" y="${toString (legendY - 10)}" width="12" height="12" rx="3" fill="#0f172a"/>
        <text x="482" y="${toString legendY}" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="11" fill="#64748b">machine</text>
        <text x="24" y="${toString (legendY + 18)}" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="11" fill="#94a3b8">flake and home modules reach the machine through its module set; each edge is a tag-selected service</text>
      '';

      svg = ''
        <svg xmlns="http://www.w3.org/2000/svg" width="${toString svgWidth}" height="${toString svgHeight}" viewBox="0 0 ${toString svgWidth} ${toString svgHeight}" role="img" aria-labelledby="t d">
        <title id="t">phoenix architecture</title>
        <desc id="d">Four audiences: ${toString (builtins.length flakeFiles)} flake modules evaluated once per system, ${toString (builtins.length homeFiles)} home modules per user, ${toString (builtins.length serviceNodes)} clan services selected by tag, ${toString (builtins.length machines)} machine. Each edge is one instance reaching the machine its tag selects.</desc>
        <defs>
          <marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M 0 0 L 10 5 L 0 10 z" fill="#94a3b8"/>
          </marker>
        </defs>
        <rect width="100%" height="100%" fill="#ffffff"/>
        <text x="24" y="30" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="18" font-weight="700" fill="#0f172a">phoenix</text>
        <text x="24" y="48" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="12" fill="#64748b">generated by nix build .#architecture — one axis: who a file is for</text>
        ${header "flake" "modules/flake · per system"}
        ${header "home" "modules/home · per user"}
        ${header "services" "modules/clanServices · per machine set"}
        ${header "machines" "machines · one each"}
        ${lib.concatMapStrings (n: box "flake" flakeIdx.${n} n "#f8fafc" "#cbd5e1" "#0f172a") flakeFiles}
        ${lib.concatMapStrings (n: box "home" homeIdx.${n} n "#f0fdf4" "#bbf7d0" "#0f172a") homeFiles}
        ${lib.concatMapStrings (n: serviceBox serviceIdx.${n} n) serviceNodes}
        <rect x="${toString colX.machines}" y="${toString machineY}" width="${toString colW}" height="60" rx="6" fill="#0f172a" stroke="#0f172a" stroke-width="1.5"/>
        ${lib.concatMapStrings (
          n:
          ''<text x="${toString (colX.machines + 12)}" y="${toString (machineY + 24)}" font-family="ui-sans-serif, system-ui, -apple-system, sans-serif" font-size="13" fill="#ffffff">${n}</text>''
        ) machines}
        ${edgesSvg}${legend}</svg>
      '';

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
            svgFile = builtins.toFile "architecture.svg" svg;
            inherit expected;
          }
          ''
            mkdir -p "$out"
            cp "$md" "$out/architecture.md"
            cp "$jsonFile" "$out/architecture.json"
            cp "$svgFile" "$out/architecture.svg"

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
            committedSvg = ../../docs/architecture.svg;
          }
          ''
            if ! cmp -s "$arch/architecture.md" "$committed"; then
              echo "architecture: docs/architecture.md is stale"
              echo "  nix build .#architecture && cp result/architecture.md docs/architecture.md"
              exit 1
            fi
            if ! cmp -s "$arch/architecture.svg" "$committedSvg"; then
              echo "architecture: docs/architecture.svg is stale"
              echo "  nix build .#architecture && cp result/architecture.svg docs/architecture.svg"
              exit 1
            fi
            touch $out
          '';
    };
}
