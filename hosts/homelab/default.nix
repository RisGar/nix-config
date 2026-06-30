{
  pkgs,
  lib,
  config,
  ...
}:
{

  imports = [
    ./ai.nix
    ./anime-sync.nix
    ./auth.nix
    ./backup
    ./bookmarks.nix
    ./disk-config.nix
    ./files.nix
    ./git
    ./hardware-configuration.nix
    ./location.nix
    ./media.nix
    ./metrics
    ./pds.nix
    ./photos.nix
    ./recipes.nix
    ./reverse-proxy.nix
    ./sharing.nix
    ./speedtest.nix
    ./static
    ./torrent.nix
  ];

  options = {
    vars = lib.mkOption {
      type = lib.types.attrs;
      default = { };
    };
  };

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
      trash-cli
    ];

    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        PermitRootLogin = "no";
      };
    };

    services.postgresql.enableTCPIP = false; # every service connects over /run/postgresql, so don't expose the server

    services.redis.package = pkgs.valkey;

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
        "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVA1J/M1XzpkFyv0FlV6XVIIVM5ssUizqh/BANVftKdyhZI9uHWsnqhu8RYmiF1iYSqYJssr/dBre5Bk/3H0UrF/Qq3hgwbasfZZVxih2JFdR33rnWUXNo6jLN6N00B40bHyBhpGUTvJGAGsID0zedrV3HmNZcy1dP06v83mT5BBy8TGE80AwbHaiFsoFCdMqqHkpSuh5jFBfEXW75lL9Jw/91vOOvYXm63vbHa3XmDSnKRj4tmXFHMYMdVjQZNoCU/sXW6tFzPzcaNVFadEEHmXQmCjBumKnf7b+ucxJqxhhlMAdK+TKPL2bxIUZOkwKZ61aQeoJdFbN/gx1JN+DsDR8lvV2UkPeRLCb8vfVjMSJOntvphCOCIyFlvFSE952tObOYHbiZ1VIJwd4ge5oaTJu4TybJbJ+FdCSmEAALKkfCPJoStu3VaGH729jilB5/JCc6mXMMW90RxClGGEJpq4ikVQbx8WpJC76TO2jOF89c4NxGn+FFJ+Py9ZmHMl2bog77FVUJTVS1Yd8OBQ98bePAwqRg/Vi1jHzv8Bh8xT70lSb5NOZjHzn7M9/O2hGDsHl/KZ3umQAkmcFlPz7Du4JT+2PILH4iC/hVfjf9gY8qD3cPEb+EjD4wYmK9PtElR/hJPZbEtCzmHka5jD3wPIJUhzJ5aZj35134+7dJAR0NHIpQuVvH5JtVq+yZOau/mkl6S08dE6q7hbsUo5j897fPX59f4NytLhUp4G51uEdh/rbDbsuvV2LlHc3qlyK2TQCxSs0v3rHDVpSoHwAZ1v0U8sfHhgQkGMNiCzyE9v/qEDlDPJIiHyEMQwsf5PRZ+qTqXGlNWvz07KF3AUUPa5PpYIUtvcYuQcX4UBPo3zf3waEUJAr5Ey1Gr6KNBEXfCNO22ImEOKyYFHAPVwIpT3iencMkIaQ/+OgwRc6Tz/GalWcVBN83QWiVj7j0MXfAL5FINMc8IIh7KSwmbY5+NdzYQL+ulzj/ndpfRw1FBTxK2JQ8XkAG69vVMqrQFXujkU7ybEcwaUcaolfQDdgw1BNQTzybHisI2zS6yOQ4bP1Fc0+4aIjezWYG6mScFZnS2RFHS9w3Z4OtREJ+HGEYRLOoqZbgyv6MHwdzip3DxE3fk5nrce3LWQz3kzeEqu3SdcZRzz5mF9otg/JslakEOhQ60/dhaylG/BXrUiqpJVeYrPVoDh1aPt1fwqmGJx+Bq77Z322npcJrEK+/WT0wrWQwNOHYaBIQb53h6OydW8rpkAv6w/erbuXvRhGPALvw7zXZF5s3pcT8HckFDfKkkdy8d+aaxiqTzQXKu0YidD0Yhlv5nGHnSFR6Xo7mnX0pSKirwp/Maif1xtpXWt473dLg87xvafAYZGbtMitZ2twC+/9/MdOXBtC6Gh21H3rjDGtZbfGXPVaynQ+KFUkm65ulMMurHIRV10p6osB/wDAt/fndj7FFyACOafAmFmhp46A00MwfUGxXq9K04xlj+auRxw3XlYtrRyTFv0zB/ykNkqJ2JA7W5nevHE9cbCVe4aioM+NDLxj6jicv9kmRT6f9J9sF5c5OY0ch7zkYPZW3OrvDobsu2cc+IsDp+nZYHZ4SjOzEHchIo0Ru/dxoK9nSqYYRdrCFC6s5LPLha0du5OlQqiLmj4kVDEszQvXWiwbw19pd6Jp+ha8xcLNeVxNSupmrlAgTc4QcTFeEEMtD4zc3eIs22R0JgYBBRwEmPROK2a1QeURmvdk9bNv4dW/Nqfd+5MWHWDIW9TphvFO1njtvCHgPv0H572F7DbJYf"
      ];
    };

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

    systemd.tmpfiles.rules = [ "d /mnt/external 0755 root root -" ];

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
  };
}
