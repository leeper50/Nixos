# The disks' serials are set in OpenTofu/main.tf.
let
  btrfsOptions = [
    "compress=zstd"
    "noatime"
  ];
  mkXfsDisk = name: mountpoint: {
    type = "disk";
    device = "/dev/disk/by-id/virtio-lorkhan-${name}";
    content = {
      type = "gpt";
      partitions.data = {
        size = "100%";
        content = {
          type = "filesystem";
          format = "xfs";
          inherit mountpoint;
          mountOptions = [ "noatime" ];
        };
      };
    };
  };
in
{
  disko.devices.disk = {
    main = {
      type = "disk";
      device = "/dev/disk/by-id/virtio-lorkhan-root";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            priority = 1;
            name = "ESP";
            start = "1M";
            end = "128M";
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
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "/root" = {
                  mountpoint = "/";
                  mountOptions = btrfsOptions;
                };
                "/home" = {
                  mountpoint = "/home";
                  mountOptions = btrfsOptions;
                };
                "/nix" = {
                  mountpoint = "/nix";
                  mountOptions = btrfsOptions;
                };
                "/swap" = {
                  mountpoint = "/.swapvol";
                  swap.swapfile.size = "4G";
                };
              };
            };
          };
        };
      };
    };
    data = mkXfsDisk "data" "/mnt/attic";
    docker = mkXfsDisk "docker" "/var/lib/docker";
  };
}
