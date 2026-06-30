{
  pkgs,
  lib,
  config,
  ...
}:
{

  imports = [
    ./ai.nix
    ./auth.nix
    ./backup
    ./bookmarks.nix
    ./git
    ./disk-config.nix
    ./files.nix
    ./hardware-configuration.nix
    ./location.nix
    ./media.nix
    ./metrics
    ./photos.nix
    ./pds.nix
    ./static
    ./recipes.nix
    ./reverse-proxy.nix
    ./torrent.nix
    ./sharing.nix
  ];

  options = {
    vars = lib.mkOption {
      type = lib.types.attrs;
      default = { };
    };
  };

  # nixos-anywhere --flake .#homelab --generate-hardware-config nixos-generate-config ./hosts/homelab/hardware-configuration.nix <hostname>
  config = {
    sops = {
      defaultSopsFile = ./secrets.yaml;
      age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      secrets = {
        "user-rishab" = {
          neededForUsers = true;
        };
        "user-root" = {
          neededForUsers = true;
        };
      };
    };

    boot = {
      loader.systemd-boot = {
        enable = true;
        editor = false;
      };
      loader.efi.canTouchEfiVariables = true;

      supportedFilesystems = [ "zfs" ];
      kernelParams = [ "zfs.zfs_arc_max=6442450944" ];

      zfs.forceImportRoot = false; # TODO: ?

      growPartition = false;
    };

    services.zfs.autoScrub.enable = true;
    services.zfs.autoScrub.interval = "weekly";

    nixpkgs.config = {
      allowBroken = true;
      allowUnfree = true;
    };

    environment.systemPackages = with pkgs; [
      vim
      git
      yazi
      mediainfo
      exiftool
      aria2
    ];

    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        PermitRootLogin = "no";
      };
    };

    services.postgresql.enableTCPIP = false; # Every service connects over /run/postgresql, so don't expose the server

    users.users.root = {
      hashedPasswordFile = config.sops.secrets.user-root.path;
    };

    users.users.rishab = {
      isNormalUser = true;
      hashedPasswordFile = config.sops.secrets.user-rishab.path;
      description = "default user";
      extraGroups = [
        "users"
        "wheel"
        "samba"
        config.services.transmission.group
        config.services.papra.group
      ];
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKmBZ3bwIN+dktLVqVRq8DxFuz8Obm0dEt3wr1+ahTHQ"
      ];
    };

    users.users.cloudflared = {
      isSystemUser = true;
      group = "cloudflared";
    };
    users.groups.cloudflared = { };

    system.stateVersion = "26.05";

    nix.package = pkgs.lixPackageSets.stable.lix;
    nix.settings = {
      trusted-users = [
        "@wheel"
      ];
      experimental-features = [
        "nix-command"
        "flakes"
        # "pipe-operator"
      ];
      auto-optimise-store = true;
      extra-substituters = [ "https://tranquil.cachix.org" ];
      extra-trusted-public-keys = [
        "tranquil.cachix.org-1:PoO+mGL6a6LcJiPakMDHN4E218/ei/7v2sxeDtNkSRg="
      ];
    };
    nix.gc.automatic = true;

    fileSystems = {
      "/mnt/external" = {
        device = "/dev/disk/by-uuid/030f15d4-3c55-403f-b6e1-de2abd2912e0";
        fsType = "ext4";
      };
      "/export/external" = {
        device = "/mnt/external";
        fsType = "none";
        options = [ "bind" ];
      };
    };

    networking = {
      hostName = "Rishabs-Homelab";
      hostId = "a526fc5e";

      firewall.enable = true;

      usePredictableInterfaceNames = true;

      defaultGateway = "192.168.178.1";
      nameservers = [
        "9.9.9.11"
        "149.112.112.11"
      ];

      interfaces.ens18.ipv4.addresses = [
        {
          address = "192.168.178.42";
          prefixLength = 24;
        }
      ];
    };

    security.sudo = {
      wheelNeedsPassword = false;
      execWheelOnly = true;
    };

    apps."speed" = {
      port = config.services.librespeed.settings.listen_port;
      ipv6 = true;
      access = "authenticated";
    };

    services.librespeed = {
      enable = true;
      domain = config.apps."speed".hostname;
      settings = {
        bind_address = "::1";
      };
      frontend = {
        enable = true;
        useNginx = false;
        contactEmail = "privacy@${config.vars.FQDN}";
      };
    };
  };
}
