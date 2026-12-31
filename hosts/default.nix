# Host inventory consumed by flake.nix (`nixosConfigurations`,
# `darwinConfigurations`, and `proxmoxVms`).
#
# `proxmox` sets a VM's shape for OpenTofu (see OpenTofu/main.tf for defaults).
# Only hosts that set it are created by OpenTofu.
#
# `aliases` are other names a host answers to while it is being renamed: extra
# flake outputs (comin builds the running host's name), DNS records and Caddy
# domains. Drop them once every host has switched.
{
  akatosh = {
    aliases = [ "workstation" ];
    channel = "unstable";
    modules = [
      ./akatosh
    ];
    profile = "gui";
  };

  kyne = {
    aliases = [ "laptop" ];
    channel = "unstable";
    modules = [
      ./kyne
    ];
    profile = "gui";
  };

  lorkhan = {
    aliases = [ "nas" ];
    channel = "stable";
    modules = [
      ./proxmox-vm
      ./proxmox-vm/lorkhan
    ];
    profile = "cli";
    proxmox = {
      node_name = "tower";
      vm_id = 1004;
      cores = 10;
      memory = 20480;
      datastore_id = "nvme_tower";
      disk_size = 256;
      data_disk_size = 200;
      extra_disks.docker = 128;
      pci_mappings = [
        "tower-sata"
        "tower-igpu"
      ];
      usb_mappings = [
        "zigbee"
        "zwave"
      ];
    };
  };

  magnus = {
    aliases = [ "servercheap" ];
    channel = "stable";
    modules = [
      ./magnus
    ];
    profile = "cli";
  };

  mara = {
    aliases = [ "ser8" ];
    channel = "unstable";
    modules = [
      ./mara
    ];
    profile = "gui";
  };

  xarxes = {
    aliases = [ "macbook" ];
    channel = "unstable";
    class = "darwin";
    modules = [
      ./xarxes
    ];
    profile = "gui";
    system = "aarch64-darwin";
  };

  zenithar = {
    aliases = [ "action-runner" ];
    channel = "stable";
    modules = [
      ./proxmox-vm
      ./proxmox-vm/zenithar
    ];
    profile = "cli";
    proxmox = {
      node_name = "tower";
      vm_id = 1005;
      cores = 6;
      memory = 8192;
      datastore_id = "nvme_tower";
      disk_size = 128;
      data_disk_size = 0;
    };
  };
}
