# The guest a sandboxed command runs in.
#
# This file is the whole configuration. It is deliberately small: every line is a
# constraint the isolation check asserts, and a reader can audit all of it.
#
# A VM rather than a namespace because the bubblewrap sandbox shares the host kernel and
# the host's nix daemon: measured there, `/nix/var/nix/daemon-socket/socket` is
# world-writable and reachable, so a sandboxed client could write the host store and make
# the daemon fetch from the internet with the sandbox's own network unshared. It also has
# no `pids.max`/`memory.max`. A guest kernel removes all three.
{ lib, ... }:
{
  # A test guest boots the kernel directly; a bootloader would be an image nothing runs.
  boot.loader.grub.enable = lib.mkForce false;
  boot.loader.systemd-boot.enable = lib.mkForce false;

  virtualisation = {
    # Bounded at boot, so a fork bomb or an OOM cannot take the host with it.
    memorySize = 1024;
    cores = 1;
    diskSize = 1024;

    # No vlan: no tap, and no route to any other machine.
    vlans = [ ];
  };

  # No address is acquired even on the interface the driver leaves behind.
  networking.useDHCP = lib.mkForce false;

  # The resolver would be a name-to-address path the guest does not otherwise have.
  services.resolved.enable = lib.mkForce false;

  # What a sandboxed command gets: a shell and coreutils. Anything else is declared by
  # the caller with `--pkg`, which is appended to `environment.systemPackages` at build
  # time -- so a command never installs anything at run time.
  environment.systemPackages = [ ];

  system.stateVersion = "25.05";
}
