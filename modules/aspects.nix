# Aspects: modules that do not know which machine they run on.
#
# An aspect is a function from what a machine knows about itself to a NixOS module.
# Resolved, it is an ordinary module, so it travels through Clan's existing
# `extraModules` seam (clan.nix) like any other module -- nothing in clan-core
# changes, and there is no second way to reach a machine.
#
# Deliberately not Den: importing `den.flakeModules.default` made `nix eval` call
# `builtins.fetchTarball` (den's nix/lib/fx.nix, nix/lib/schema.nix), so a locked
# flake would fetch code outside its lock; it also sets `systems = den.systems`,
# re-enabling eight platforms this repository closed. See docs/adr/0004.
#
# Parametric on purpose: an aspect resolved here does NOT see a Clan machine's
# `specialArgs` (measured -- `username` is not in scope), so anything
# machine-specific is passed in rather than inherited.
let
  aspects = {
    nix-housekeeping = { flake }: {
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
in
aspects
// {
  # Resolve one aspect and refuse an empty result.
  #
  # A module that defines nothing is still valid Nix: it evaluates, the machine
  # builds, and the aspect silently contributes nothing. That is how a missing
  # class key went unnoticed -- `programs.nh.enable` stayed false with no error
  # anywhere. Naming the aspect in the message is the whole point; without it the
  # failure has no symptom.
  resolve =
    name: args:
    let
      module = (builtins.getAttr name aspects) args;
    in
    if module == { } then throw "aspect '${name}' resolved to an empty module" else module;
}
