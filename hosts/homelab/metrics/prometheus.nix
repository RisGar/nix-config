{ config, ... }:
let
  exporterTarget = name: "127.0.0.1:${toString config.services.prometheus.exporters.${name}.port}";
in
{
  services.prometheus = {
    enable = true;
    port = 9090;
    listenAddress = "127.0.0.1";

    exporters.node = {
      enable = true;
      enabledCollectors = [ "systemd" ];
      port = 9002;
      listenAddress = "127.0.0.1";
    };

    # Exporters themselves are enabled in ./exporters.nix; the ports are read back from their options so the two files cannot drift apart.
    scrapeConfigs = [
      {
        job_name = "prometheus";
        static_configs = [ { targets = [ "127.0.0.1:${toString config.services.prometheus.port}" ]; } ];
      }
      {
        job_name = "node";
        static_configs = [ { targets = [ (exporterTarget "node") ]; } ];
      }
      {
        job_name = "yopass";
        static_configs = [
          { targets = [ "127.0.0.1:${toString config.services.yopass.settings.METRICS_PORT}" ]; }
        ];
      }
      {
        job_name = "caddy";
        static_configs = [ { targets = [ "127.0.0.1:2019" ]; } ];
      }
      {
        job_name = "cloudflared";
        static_configs = [ { targets = [ "127.0.0.1:20241" ]; } ];
      }
      {
        job_name = "postgres";
        static_configs = [ { targets = [ (exporterTarget "postgres") ]; } ];
      }
      {
        # redis_exporter's multi-target mode: one process, one job, a target per instance
        job_name = "redis";
        metrics_path = "/scrape";
        static_configs = [
          {
            targets = [
              "unix:///run/redis-immich/redis.sock" # immich's cache
              "unix:///run/redis-dawarich/redis.sock" # dawarich's cache
            ];
          }
        ];
        relabel_configs = [
          {
            source_labels = [ "__address__" ];
            target_label = "__param_target";
          }
          {
            source_labels = [ "__param_target" ];
            target_label = "instance";
          }
          {
            target_label = "__address__";
            replacement = exporterTarget "redis";
          }
        ];
      }
      {
        job_name = "smartctl";
        static_configs = [ { targets = [ (exporterTarget "smartctl") ]; } ];
      }
    ];
  };
}
