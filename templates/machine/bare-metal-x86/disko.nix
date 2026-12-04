# The disk this machine gets on first install, read by `disko --flake .#<name>` and by
# `clan machines install`. One encrypted root; /boot is a plain vfat ESP because the
# bootloader has to read it before anything can ask for a passphrase.
#
# `device` is the only line that needs the hardware: take it from `ls -l /dev/disk/by-id`
# on the target. A path like /dev/sda is not stable across reboots and must not be used.
#
# The passphrase is asked for at install and never stored: disko prompts, and no
# passwordFile is set here, so nothing in the repository can decrypt the disk.
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/CHANGE-ME";
    content = {
      type = "gpt";
      partitions = {
        bios = {
          size = "1M";
          type = "EF02";
        };
        ESP = {
          size = "512M";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "luks";
            name = "cryptroot";
            # Trim passes through: without it an SSD's write amplification is the
            # price of encryption, and the discard leak is already public on this disk.
            extraOpenArgs = [ "--allow-discards" ];
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/";
            };
          };
        };
      };
    };
  };
}
