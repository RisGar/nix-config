{
  config,
  lib,
  tangled,
  ...
}:
let
  stateRoot = "/mnt/external/ci";
  port = 6555;

  imageDir = "${stateRoot}/images";
in
{
  apps."ci" = {
    port = port;
    ipv6 = true;
  };

  sops.secrets."spindle/key" = { };

  virtualisation.docker.enable = lib.mkForce false;

  services.tangled.spindle = {
    enable = true;
    keyPath = config.sops.secrets."spindle/key".path;
    contact.email = "privacy@${config.vars.FQDN}";

    server = {
      hostname = config.apps."ci".hostname;
      owner = "did:plc:mfihrp3su3tfvttzjzzzolqe";
      listenAddr = "[::1]:${toString port}";
      metricsListenAddr = "127.0.0.1:9092"; # the module default 9091 is deluge's RPC port
      dbPath = "${stateRoot}/spindle.db";
      repoDir = "${stateRoot}/repos";
      hydrant.dir = "${stateRoot}/hydrant";

      priorityKnots = [ config.apps."git".hostname ];
      corsOrigins = [ "https://tangled.org" ]; # only the web app talks to it from a browser
    };

    mill.artifactStore = "disk";
    artifactStores = {
      disk.dir = "${stateRoot}/logs";
      s3.bucket = "";
    };

    cache = {
      backend = "disk";
      diskDir = "${stateRoot}/cache";
      maxBytes = 20 * 1024 * 1024 * 1024; # LRU-evicted past 20 GiB
    };

    pipelines = {
      workflowTimeout = "15m";

      microvm = {
        inherit imageDir;
        overlayDir = "${stateRoot}/overlay";

        limits = {
          total = {
            memoryMiB = 8192;
            vcpus = 4;
            diskMiB = 102400;
          };
          workflow = {
            memoryMiB = 6144;
            vcpus = 2;
            diskMiB = 40960;
          };
        };

        cgroup.enable = true;
      };

      nixCache = {
        readUrls = [ "https://cache.nixos.org" ];
        trustedPublicKeys = [ "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=" ];
      };
    };

    quota.repo = {
      workflowVCPUs = 2;
      workflowMemoryMiB = 4096;
    };
  };

  systemd.tmpfiles.rules = [
    "d ${stateRoot} 0750 root root -"
    "d ${stateRoot}/repos 0750 root root -"
    "d ${stateRoot}/logs 0750 root root -"
    "d ${stateRoot}/cache 0750 root root -"
    "d ${stateRoot}/overlay 0750 root root -"
    "d ${stateRoot}/hydrant 0750 root root -"
    "d ${imageDir} 0750 root root -"
    "L+ ${imageDir}/nixos - - - - ${tangled.packages.x86_64-linux.spindle-nixos-image}"
  ];
}
