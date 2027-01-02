{
  config,
  globals,
  lib,
  localLib,
  secrets,
  ...
}:
let
  sambaUsers = [ "walter" ];
  macSettings = {
    "fruit:encoding" = "native";
    "fruit:metadata" = "stream";
    "fruit:posix_rename" = "yes";
    "vfs objects" = "fruit streams_xattr";
  };
  timeMachineSettings = {
    "vfs objects" = "catia fruit streams_xattr";
    "fruit:time machine" = "yes";
    "durable handles" = "yes";
    "kernel oplocks" = "no";
    "kernel share modes" = "no";
    "posix locking" = "no";
  };
in
{
  age.secrets = lib.genAttrs (map (user: "user_${user}_clear.age") sambaUsers) (name: {
    file = "${secrets}/${name}";
  });
  networking.firewall = lib.mkMerge [
    (localLib.mkFirewallRules {
      service = "samba";
      sources = globals.networking.lan.subnets;
      tcpPorts = [
        139 # NetBIOS session
        445 # SMB
      ];
      udpPorts = [
        137 # NetBIOS name service
        138 # NetBIOS datagram
      ];
    })
    (localLib.mkFirewallRules {
      service = "samba-wsdd";
      sources = globals.networking.lan.subnets ++ [ globals.networking.lan.ipv6.linkLocalSubnet ];
      tcpPorts = [ 5357 ]; # WSD transfer
      udpPorts = [ 3702 ]; # WS-Discovery
    })
  ];
  services.avahi.extraServiceFiles = {
    smb = ''
      <?xml version="1.0" standalone='no'?>
      <!DOCTYPE service-group SYSTEM "avahi-service.dtd">
      <service-group>
        <name replace-wildcards="yes">%h</name>
        <service>
          <type>_smb._tcp</type>
          <port>445</port>
        </service>
      </service-group>
    '';
    timemachine = ''
      <?xml version="1.0" standalone='no'?>
      <!DOCTYPE service-group SYSTEM "avahi-service.dtd">
      <service-group>
        <name replace-wildcards="yes">%h</name>
        <service>
          <type>_device-info._tcp</type>
          <port>0</port>
          <txt-record>model=TimeCapsule8,119</txt-record>
        </service>
        <service>
          <type>_adisk._tcp</type>
          <port>9</port>
          <txt-record>dk0=adVN=TimeMachine,adVF=0x82</txt-record>
          <txt-record>sys=waMA=0,adVF=0x100</txt-record>
        </service>
      </service-group>
    '';
  };
  services.samba-wsdd = {
    enable = true;
    workgroup = "WORKGROUP";
  };
  services.samba = {
    enable = true;
    settings = {
      global = {
        "hosts allow" = lib.concatStringsSep " " (
          globals.networking.lan.subnets
          ++ globals.networking.netbird.subnet
          ++ [
            "127.0.0.1"
            "::1"
          ]
        );
        "hosts deny" = "ALL";
        "min protocol" = "SMB3";
        "security" = "user";
        "server signing" = "auto";
        "server string" = "NixOS File Server";
        "smb encrypt" = "required";
        "smb3 unix extensions" = "yes";
        "workgroup" = "WORKGROUP";
      };
      docker = {
        comment = "Docker volumes";
        path = "/mnt/docker";
        browseable = "yes";
        writable = "yes";
        "create mask" = "0664";
        "directory mask" = "0775";
        "strict locking" = "no";
        "valid users" = "@users";
      };
      Media = {
        comment = "Bulk media storage";
        path = "/mnt/data/Media";
        browseable = "yes";
        writable = "yes";
        "create mask" = "0664";
        "directory mask" = "0775";
        "strict locking" = "no";
        "valid users" = "@users";
      }
      // macSettings;
      homes = {
        comment = "Home directories";
        browseable = "no";
        writable = "yes";
        path = "/mnt/data/home/%S";
        "create mask" = "0700";
        "directory mask" = "0700";
        "strict locking" = "no";
        "valid users" = "%S";
      }
      // macSettings;
      TimeMachine = {
        comment = "Time Machine backups";
        path = "/mnt/safe/TimeMachine";
        browseable = "yes";
        writable = "yes";
        "create mask" = "0600";
        "directory mask" = "0700";
        "strict locking" = "no";
        "valid users" = "walter";
      }
      // timeMachineSettings;
    };
  };
  systemd = {
    services = lib.mkMerge [
      (lib.genAttrs
        (map (name: "samba-${name}") [
          "nmbd"
          "smbd"
          "winbindd"
        ])
        (_: {
          unitConfig.RequiresMountsFor = [
            "/mnt/data"
            "/mnt/safe"
          ];
        })
      )
      {
        samba-smbd.preStart = ''
          install -d -m 0700 -o walter -g walter /mnt/safe/TimeMachine
        '';
        samba-smbd.postStart =
          let
            setupUser =
              user:
              let
                passwordPath = config.age.secrets."user_${user}_clear.age".path;
                smbpasswd = "${config.services.samba.package}/bin/smbpasswd";
              in
              ''
                (echo $(< ${passwordPath});
                 echo $(< ${passwordPath})) | \
                  ${smbpasswd} -s -a ${user}
              '';
          in
          ''
            ${builtins.concatStringsSep "\n" (map setupUser sambaUsers)}
          '';
      }
    ];
  };
}
