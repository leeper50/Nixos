let
  btrfsOptions = [
    "compress=zstd"
    "noatime"
  ];
  mkSubvolume = mountpoint: {
    inherit mountpoint;
    mountOptions = btrfsOptions;
  };
  mkEsp = content: {
    priority = 1;
    size = "2G";
    type = "EF00";
    content = {
      type = "filesystem";
      format = "vfat";
    }
    // content;
  };
  swap = {
    priority = 2;
    size = "16G";
    content.type = "swap";
  };
in
{
  disko.devices.disk = {
    # disko formats disks in alphabetical order, and this one's root partition
    # has to exist before mkfs.btrfs runs on "primary".
    mirror = {
      type = "disk";
      device = "/dev/disk/by-id/nvme-SOLIDIGM_SSDPFKNU010TZ_BTEH23111BHC1P0B";
      content = {
        type = "gpt";
        partitions = {
          # Spare: formatted, but not mounted or kept in sync with /boot.
          ESP = mkEsp { };
          inherit swap;
          root.size = "100%";
        };
      };
    };
    primary = {
      type = "disk";
      device = "/dev/disk/by-id/nvme-Samsung_SSD_970_EVO_1TB_S5H9NS0NB78003F";
      content = {
        type = "gpt";
        partitions = {
          ESP = mkEsp {
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
          inherit swap;
          root = {
            size = "100%";
            content = {
              type = "btrfs";
              extraArgs = [
                "-f"
                "-d raid1"
                "-m raid1"
                "/dev/disk/by-partlabel/disk-mirror-root"
              ];
              subvolumes = {
                "/root" = mkSubvolume "/";
                "/home" = mkSubvolume "/home";
                "/nix" = mkSubvolume "/nix";
                "/attic" = mkSubvolume "/mnt/attic";
                "/docker" = mkSubvolume "/var/lib/docker";
                "/safe" = mkSubvolume "/mnt/safe";
              };
            };
          };
        };
      };
    };
  };
}
