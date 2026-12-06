# The map, read from the evaluation.
#
# Every node is an attribute of the evaluated flake: the inputs the services are built
# from, `clan.inventory.instances`, `nixosConfigurations`, and each machine's
# `home-manager.users`. Nothing here walks a directory, so the picture describes what the
# configuration *does* rather than where its files happen to sit -- and the same generator
# works on any flake.
#
# Faces an unavoidable limit, recorded in `docs/architecture.md`: a per-file map ("this
# module sets that option") cannot be built, because reading option definitions forces
# defaults that throw on this platform and `builtins.tryEval` does not contain them.
{ config, ... }:
let
  # `config.flake` exists at module scope only: inside `perSystem` that name is the
  # per-system config, which carries no flake outputs.
  inherit (config) flake;
in
{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    let

      # Mermaid node ids: letters, digits and underscore only.
      id = s: builtins.replaceStrings [ "/" "." "-" " " ] [ "_" "_" "_" "_" ] s;

      machines = builtins.attrNames (flake.nixosConfigurations or { });

      inventory =
        flake.clan.inventory or {
          instances = { };
          machines = { };
        };

      # clan accepts three tag spellings -- `[ "x" ]`, `tags.x = { }`, `machines.<n> = { }`
      # -- so normalise before reading them.
      tagNames =
        tags:
        if builtins.isList tags then
          tags
        else if builtins.isAttrs tags then
          builtins.attrNames tags
        else
          [ ];

      machineTags = m: tagNames (inventory.machines.${m}.tags or { });

      rawInstances = lib.mapAttrsToList (
        name: i:
        let
          tags = lib.unique (lib.concatMap (r: tagNames (r.tags or { })) (lib.attrValues (i.roles or { })));
        in
        {
          inherit name tags;
          module = i.module.name or name;
          input = i.module.input or "self";
          machinesOf = lib.filter (m: lib.any (t: lib.elem t tags) (machineTags m)) machines;
        }
      ) (inventory.instances or { });

      # The records the map is built from are validated through the same module system
      # Clan runs, with `lib.types` -- not a second one. A field renamed upstream fails
      # here, naming the option, instead of being swallowed by an `or` default and drawn
      # as an empty box.
      instanceType = lib.types.submodule {
        options = {
          name = lib.mkOption { type = lib.types.str; };
          module = lib.mkOption { type = lib.types.str; };
          input = lib.mkOption { type = lib.types.str; };
          tags = lib.mkOption { type = lib.types.listOf lib.types.str; };
          machinesOf = lib.mkOption { type = lib.types.listOf lib.types.str; };
        };
      };

      validatedInstances =
        (lib.evalModules {
          modules = [
            {
              options.instances = lib.mkOption { type = lib.types.attrsOf instanceType; };
              config.instances = builtins.listToAttrs (
                map (i: {
                  inherit (i) name;
                  value = i;
                }) rawInstances
              );
            }
          ];
        }).config.instances;

      instances = lib.attrValues validatedInstances;

      # A user belongs to the machine whose configuration declares it.
      users = lib.concatMap (
        m:
        map (u: {
          name = u;
          machine = m;
        }) (builtins.attrNames (flake.nixosConfigurations.${m}.config.home-manager.users or { }))
      ) machines;

      # The inputs the services are actually built from, plus `self` for the local ones.
      # Listing all 13 flake inputs would draw eleven nodes with no edge into them.
      usedInputs = lib.unique (map (i: i.input) instances);

      # ---- geometry ------------------------------------------------------------
      # Unchanged from the previous layout: same pitch, same gaps, same palette.
      nodeH = 26;
      serviceH = 34;
      rowH = 44;
      colW = 210;
      colX = {
        inputs = 24;
        services = 300;
        machines = 700;
        users = 1000;
      };
      headerY = 62;
      firstRow = 88;
      svgWidth = 1240;

      edgeRows = builtins.length instances + builtins.length users;
      machineH = 20 + 12 * edgeRows;

      svgHeight = firstRow + 16 * rowH + 56;

      indexOf =
        names:
        lib.listToAttrs (
          lib.imap0 (i: n: {
            name = n;
            value = i;
          }) names
        );
      inputIdx = indexOf usedInputs;
      serviceIdx = indexOf (map (i: i.name) instances);
      machineIdx = indexOf machines;
      userIdx = indexOf (map (u: u.machine + "/" + u.name) users);

      rowY = idx: firstRow + idx * rowH;
      machineStartY = firstRow + ((builtins.length instances - builtins.length machines) * rowH) / 2;

      box = col: y: h: label: fill: stroke: text: ''
        <rect x="${toString colX.${col}}" y="${toString y}" width="${toString colW}" height="${toString h}" rx="7" fill="${fill}" stroke="${stroke}" stroke-width="1.5"/>
        <text x="${toString (colX.${col} + 12)}" y="${toString (y + 17)}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="12" fill="${text}">${label}</text>
      '';

      serviceBox = idx: i: ''
        <rect x="${toString colX.services}" y="${toString (rowY idx)}" width="${toString colW}" height="${toString serviceH}" rx="7" fill="#141b24" stroke="#b6beca" stroke-width="1.5"/>
        <text x="${toString (colX.services + 12)}" y="${toString (rowY idx + 14)}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="12" fill="#e3e6eb">${i.module}</text>
        <text x="${toString (colX.services + 12)}" y="${toString (rowY idx + 27)}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="10" fill="#b6beca">${i.name}</text>
      '';

      header = col: label: ''
        <text x="${toString colX.${col}}" y="${toString headerY}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="11" fill="#b6beca" letter-spacing="0.04em">${label}</text>
      '';

      curve = x1: y1: x2: y2: ''
        <path d="M ${toString x1} ${toString y1} C ${toString (x1 + (x2 - x1) * 0.45)} ${toString y1}, ${
          toString (x2 - (x2 - x1) * 0.45)
        } ${toString y2}, ${toString x2} ${toString y2}" fill="none" stroke="#b6beca" stroke-width="1.5" marker-end="url(#arrow)"/>
      '';

      # input -> service, service -> machine (left edge), user -> machine (right edge)
      inputEdges = lib.concatMapStrings (
        i:
        curve (colX.inputs + colW) (rowY inputIdx.${i.input} + nodeH / 2) (colX.services - 2) (
          rowY serviceIdx.${i.name} + serviceH / 2
        )
      ) instances;

      serviceEdges = lib.concatMapStrings (
        i:
        lib.concatMapStrings (
          _m:
          curve (colX.services + colW) (rowY serviceIdx.${i.name} + serviceH / 2) (colX.machines - 2) (
            machineStartY + 16 + serviceIdx.${i.name} * 12
          )
        ) i.machinesOf
      ) instances;

      userEdges = lib.concatMapStrings (
        u:
        curve colX.users (rowY userIdx."${u.machine}/${u.name}" + nodeH / 2) (colX.machines + colW + 2) (
          machineStartY + 16 + (builtins.length instances + userIdx."${u.machine}/${u.name}") * 12 + 6
        )
      ) users;

      legendY = svgHeight - 32;
      legend = ''
        <rect x="24" y="${toString (legendY - 10)}" width="12" height="12" rx="3" fill="#141b24" stroke="#485263" stroke-width="1.5"/>
        <text x="42" y="${toString legendY}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="11" fill="#b6beca">input</text>
        <rect x="130" y="${toString (legendY - 10)}" width="12" height="12" rx="3" fill="#141b24" stroke="#b6beca" stroke-width="1.5"/>
        <text x="148" y="${toString legendY}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="11" fill="#b6beca">clan service</text>
        <rect x="262" y="${toString (legendY - 10)}" width="12" height="12" rx="3" fill="#141b24" stroke="#f1cf8a" stroke-width="1.5"/>
        <text x="280" y="${toString legendY}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="11" fill="#b6beca">machine</text>
        <rect x="374" y="${toString (legendY - 10)}" width="12" height="12" rx="3" fill="#141b24" stroke="#78dba9" stroke-width="1.5"/>
        <text x="392" y="${toString legendY}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="11" fill="#b6beca">user</text>
        <text x="24" y="${toString (legendY + 20)}" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="11" fill="#7a899f">a service reaches the machines its role tags select; a user belongs to the machine that declares it</text>
      '';

      svg = ''
        <svg xmlns="http://www.w3.org/2000/svg" width="${toString svgWidth}" height="${toString svgHeight}" viewBox="0 0 ${toString svgWidth} ${toString svgHeight}" role="img" aria-labelledby="t d">
        <title id="t">architecture</title>
        <desc id="d">Read from the evaluated flake: ${toString (builtins.length usedInputs)} inputs, ${toString (builtins.length instances)} clan services, ${toString (builtins.length machines)} machines, ${toString (builtins.length users)} users. Each edge is a relation the evaluation decided.</desc>
        <defs>
          <marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
            <path d="M 0 0 L 10 5 L 0 10 z" fill="#b6beca"/>
          </marker>
        </defs>
        <rect width="100%" height="100%" fill="#080a0d"/>
        <text x="24" y="30" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="17" font-weight="700" fill="#e3e6eb">architecture</text>
        <text x="24" y="48" font-family="JetBrains Mono, ui-monospace, SFMono-Regular, monospace" font-size="11" fill="#7a899f">generated by nix build .#architecture from the evaluated flake</text>
        ${header "inputs" "inputs the services are built from"}
        ${header "services" "clanServices · instances"}
        ${header "machines" "machines · from nixosConfigurations"}
        ${header "users" "users · from home-manager"}
        ${lib.concatMapStrings (
          n: box "inputs" (rowY inputIdx.${n}) nodeH n "#141b24" "#485263" "#e3e6eb"
        ) usedInputs}
        ${lib.concatMapStrings (i: serviceBox serviceIdx.${i.name} i) instances}
        ${lib.concatMapStrings (
          n: box "machines" (machineStartY + machineIdx.${n} * rowH) machineH n "#141b24" "#f1cf8a" "#e3e6eb"
        ) machines}
        ${lib.concatMapStrings (
          u: box "users" (rowY userIdx."${u.machine}/${u.name}") nodeH u.name "#141b24" "#78dba9" "#e3e6eb"
        ) users}
        ${inputEdges}${serviceEdges}${userEdges}${legend}</svg>
      '';

      md = ''
        # Architecture

        Derived by `nix build .#architecture` from the **evaluated flake**, and asserted by
        `checks.architecture`. Do not edit it: a map that is written by hand is true until the
        next move.

        ```mermaid
        graph LR
        ${lib.concatMapStrings (n: "  ${id n}[\"${n}\"]\n") usedInputs}${
          lib.concatMapStrings (i: "  ${id i.name}[\"${i.module} · ${i.name}\"]\n") instances
        }${lib.concatMapStrings (n: "  ${id n}[[\"${n}\"]]\n") machines}${
          lib.concatMapStrings (u: "  ${id u.name}([\"${u.name}\"])\n") users
        }${lib.concatMapStrings (i: "  ${id i.input} --> ${id i.name}\n") instances}${
          lib.concatMapStrings (
            i: lib.concatMapStrings (m: "  ${id i.name} --> ${id m}\n") i.machinesOf
          ) instances
        }${lib.concatMapStrings (u: "  ${id u.name} --> ${id u.machine}\n") users}```

        ## What it shows

        - **inputs** — the flake inputs the services are actually built from (`self` for the
          ones this repository defines, `clan-core` for the ones clan ships).
        - **services** — `clan.inventory.instances`, with the instance name under the module.
        - **machines** — `nixosConfigurations`.
        - **users** — `config.home-manager.users` on each machine.

        An edge is a relation the evaluation decided: a service reaches the machines its role
        tags select, and a user belongs to the machine that declares it.

        ## What it cannot show

        Which *file* sets which option. Reading `options.*.definitionsWithLocations` forces
        option defaults, and nixpkgs has defaults that throw on this platform — `boot.uki`
        references `system.build.initialRamdisk`, absent on a WSL guest, and
        `services.soundmodem` is a removed module. `builtins.tryEval` does not contain either
        error: the whole evaluation aborts. The map therefore describes entities and their
        connections, not modules.
      '';

      json = builtins.toJSON {
        inherit
          usedInputs
          instances
          machines
          users
          ;
      };

      expected = lib.concatStringsSep " " (
        usedInputs ++ map (i: i.name) instances ++ machines ++ map (u: u.name) users
      );

      arch =
        pkgs.runCommand "architecture"
          {
            nativeBuildInputs = [
              pkgs.gnugrep
              pkgs.coreutils
            ];
            md = builtins.toFile "architecture.md" md;
            svgFile = builtins.toFile "architecture.svg" svg;
            jsonFile = builtins.toFile "architecture.json" json;
            inherit expected;
          }
          ''
            mkdir -p "$out"
            cp "$md" "$out/architecture.md"
            cp "$svgFile" "$out/architecture.svg"
            cp "$jsonFile" "$out/architecture.json"
            missing=0
            for n in $expected; do
              if ! grep -qF -- "$n" "$out/architecture.md"; then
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
              echo "  bin/architecture"
              exit 1
            fi
            if ! cmp -s "$arch/architecture.svg" "$committedSvg"; then
              echo "architecture: docs/architecture.svg is stale"
              echo "  bin/architecture"
              exit 1
            fi
            touch $out
          '';
    };
}
