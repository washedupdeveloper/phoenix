# The broker, as a service rather than as part of a machine.
#
# One module, two consumers: the machine's guest imports it (modules/microvms/broker.nix)
# and the isolation check imports it directly, so the configuration the gate exercises is
# the configuration that ships. This is the same rule as `modules/flake/sandbox-guest.nix`
# and for the same reason -- a check that boots a different guest proves nothing.
#
# It is a function returning a module, so the two things that differ between consumers are
# arguments rather than a second copy: where the password hash comes from, and where the
# listener binds.
{
  # Path to a `mosquitto_passwd -U` style hash file. nixpkgs' module loads it with
  # systemd's `LoadCredential`, so the file is read by systemd as root and dropped to the
  # `mosquitto` user afterwards; a root-only file is therefore fine, and it never needs to
  # be readable by the broker's own uid.
  hashedPasswordFile,
  port ? 1883,
  # null binds every interface *inside* the consumer. On the host that was a cleartext
  # listener on the LAN; in the guest it is only reachable through the declared forward,
  # which is what makes null the right default here and a bad one on the host.
  address ? null,
  # The topic tree the single account may touch. Kept as an argument because the ACL is
  # the part a second user would change, and it is the assertion the check makes.
  acl ? [ "readwrite plants/#" ],
}:
{ lib, ... }:
{
  services.mosquitto = {
    enable = true;
    # `persistence` is nixpkgs' default (true) and is load-bearing here: the retained
    # messages under `plants/#` are what a restart must not lose, and the volume in
    # modules/microvms/broker.nix is mounted at this dataDir to keep them.
    listeners = [
      (
        {
          inherit port;
          users.plant_monitor = {
            inherit hashedPasswordFile acl;
          };
        }
        // lib.optionalAttrs (address != null) { inherit address; }
      )
    ];
  };
}
