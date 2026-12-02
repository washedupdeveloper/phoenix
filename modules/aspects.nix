# Aspects: modules that do not know which machine they run on.
#
# An aspect is named and declared per scope. The scope is a clan export key used on
# its machine axis: for each aspect, the collector resolves the most specific entry
# that matches the machine being evaluated. One clan instance therefore carries every
# machine's variant, and a machine-specific aspect needs no second instance.
#
# Resolution and its ranking live in `lib/scope.nix`; why this is not Den's aspect
# model is ADR-0004. The collector is a module whose only input is the machine's own
# `networking.hostName` -- measured: the machine evaluation carries no
# `machineName`/`machine` specialArg, so anything else would need a change to
# clan-core.
{ lib }:
let
  scope = import ../lib/scope.nix { inherit lib; };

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
{
  inherit registry;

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
