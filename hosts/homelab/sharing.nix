{ config, ... }:
{

  services.memcached = {
    enable = true;
    enableUnixSocket = true;
    extraOptions = [
      "-a"
      "0660"
    ];
  };

  apps."pass" = {
    port = 8282;
    ipv6 = true;
  };
  services.yopass = {
    enable = true;
    settings = {
      # yopass joins address:port without brackets
      ADDRESS = "[::1]";
      PORT = toString config.apps."pass".port;
      DATABASE = "memcached";
      MEMCACHED = "/run/memcached/memcached.sock";
      DISABLE_FEATURES = "true";
      DISABLE_UPLOAD = "true";
      METRICS_PORT = "9144";
      TRUSTED_PROXIES = [ config.apps."pass".hostname ];
    };
  };

  systemd.services.yopass.serviceConfig.SupplementaryGroups = [ "memcached" ];

}
