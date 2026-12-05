# `nix run .#sandbox` — run one command so it cannot change the host.
#
# The script lives in `bin/sandbox` so it can be read, diffed and run without
# evaluating anything. This exposes that same file as an app and a package, the
# way `runner` and `openspec` are reached.
#
# bubblewrap is a runtime input rather than an ambient dependency: an app whose
# whole purpose is a boundary must not depend on the caller's PATH to find the
# tool that enforces it. `sandbox` refuses to run when it is absent, so a
# missing runtime input would be a refusal, not a silent unconfined run.
_: {
  perSystem =
    { pkgs, ... }:
    let
      sandbox = pkgs.writeShellApplication {
        name = "sandbox";
        # `systemd` is here for `systemd-run`: the memory and task ceiling is a cgroup
        # property, set through a user scope. `writeShellApplication` replaces PATH with
        # these inputs, so an inherited systemd-run is invisible without it -- measured,
        # and the ceiling silently did not apply.
        runtimeInputs = with pkgs; [
          bubblewrap
          coreutils
          bash
          nix
          systemd
        ];
        text = builtins.readFile ../../bin/sandbox;
      };
    in
    {
      apps.sandbox = {
        type = "app";
        program = "${sandbox}/bin/sandbox";
      };

      # A package, not only an app, so the devshell can put it on PATH and a
      # check can drive it directly.
      packages.sandbox = sandbox;
    };
}
