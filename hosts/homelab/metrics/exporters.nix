{ ... }:
{
  services.prometheus.exporters = {
    postgres = {
      enable = true;
      listenAddress = "127.0.0.1";
      runAsLocalSuperUser = true; # server-wide queries for every database
    };

    redis = {
      enable = true;
      listenAddress = "127.0.0.1";
    };

    systemd = {
      enable = true;
      listenAddress = "127.0.0.1";
    };

    smartctl = {
      enable = true;
      listenAddress = "127.0.0.1";
      devices = [
        "/dev/sda" # system
        "/dev/sdb" # 4.5T data disk
      ];
      maxInterval = "10m";
    };
  };

  # give the dynamic user the required groups for the sockets
  systemd.services.prometheus-redis-exporter.serviceConfig = {
    SupplementaryGroups = [
      "redis-immich"
      "redis-dawarich"
    ];
  };
}
