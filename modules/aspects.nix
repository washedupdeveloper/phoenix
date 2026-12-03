# Aspects: modules that do not know which machine they run on.
#
# Each aspect is a name mapped to scope keys. The collector resolves the most specific
# entry that matches the machine being evaluated and merges the result.
#
# **The registry is global-only, and that is forced, not chosen.** A machine-scoped key
# (`":::workstation"`) cannot be delivered: the collector's definitions are forced while
# `config` is being assembled — the submodule type-check reaches them first — so reading
# the machine name from `config.networking.hostName` recurses, and so does every route to
# a name that is not a `specialArgs` entry (measured: `mkMerge` selection, `mkIf` guards,
# and `_module.args` all cycle; clan provides no machine-name specialArg). See
# docs/adr/0005-scoped-aspects.md. A machine-scoped key is therefore refused by name at
# evaluation instead of surfacing as an infinite recursion.
#
# Resolution and its ranking live in `lib/scope.nix`; why this is not Den's aspect model
# is ADR-0004.
{ lib }:
let
  scope = import ../lib/scope.nix { inherit lib; };

  # Keys that would ask the collector for a machine name it cannot read. Pure, so the
  # suite can prove the refusal without an invalid registry in the tree.
  machineScopedKeys =
    reg:
    lib.concatMap (
      entries: lib.filter (key: (scope.split key).machine != "") (builtins.attrNames entries)
    ) (builtins.attrValues reg);

  # aspect name -> scope key -> context -> NixOS module
  registry = {
    nix-housekeeping = {
      ":::" = { flake }: {
        nix.gc.automatic = false;
        programs.nix-ld.enable = true;
        programs.nh = {
          enable = true;
          clean.enable = true;
          clean.extraArgs = "--keep-since 7d --keep 4";
          inherit flake;
        };
      };
    };
  };
in
lib.throwIf (machineScopedKeys registry != [ ])
  "aspects: a machine-scoped key is not supported (${lib.concatStringsSep ", " (machineScopedKeys registry)}); the collector cannot read the machine name before config exists — see docs/adr/0005-scoped-aspects.md"
  {
    inherit registry machineScopedKeys;

    # The module clan imports for every machine. `mkMerge` of plain modules, never
    # `mkForce`: forcing a list discards what other modules contributed.
    collectorFor =
      { flake }:
      { config, ... }:
      let
        machine = config.networking.hostName;
        selected = lib.concatLists (
          lib.mapAttrsToList (name: entries: [
            (scope.resolve {
              inherit entries;
              target = { inherit machine; };
              what = "aspect '${name}' for machine '${machine}'";
            })
          ]) registry
        );
      in
      lib.mkMerge (map (aspect: aspect { inherit flake; }) selected);
  }
