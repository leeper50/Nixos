# Host inventory consumed by flake.nix (`nixosConfigurations`,
# `darwinConfigurations`, and `proxmoxVms`).
#
# `proxmox` sets a VM's shape for OpenTofu (see OpenTofu/main.tf for defaults).
# Only hosts that set it are created by OpenTofu.
{
  action-runner = {
    modules = [
      ./proxmox-vm
      ./proxmox-vm/action-runner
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

  laptop = {
    modules = [
      ./laptop
    ];
    profile = "gui";
  };

  macbook = {
    class = "darwin";
    modules = [
      ./macbook
    ];
    profile = "gui";
    system = "aarch64-darwin";
  };

  nas = {
    modules = [
      ./proxmox-vm
      ./proxmox-vm/nas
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

  racknerd = {
    modules = [
      ./racknerd
    ];
    profile = "cli";
  };

  ser8 = {
    modules = [
      ./ser8
    ];
    profile = "gui";
  };

  servercheap = {
    modules = [
      ./servercheap
    ];
    profile = "cli";
  };

  workstation = {
    modules = [
      ./workstation
    ];
    profile = "gui";
  };
}
