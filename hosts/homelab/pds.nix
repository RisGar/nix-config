{ config, ... }:
let

  handleDomain = config.vars.FQDN; # cloudflare universal SSL only covers first level
  dataDir = "/mnt/external/tranquil-pds";
in
{
  apps."pds" = {
    inherit (config.services.tranquil-pds.settings.server) port;
    aliases = [ "*.${handleDomain}" ];
    ipv6 = true;
  };

  sops.secrets."tranquil-pds-env" = { };

  services.tranquil-pds = {
    enable = true;

    database.createLocally = true;

    inherit dataDir;

    settings.storage.path = "${dataDir}/blobs";

    environmentFiles = [ config.sops.secrets."tranquil-pds-env".path ];

    settings = {
      server = {
        hostname = "pds.${config.vars.FQDN}";
        port = 3002;
        user_handle_domains = [ handleDomain ]; # new accounts get <name>.rishab.org
        max_blob_size = 104857600; # cloudflare 413s request bodies above 100 MiB (104857600 bytes, measured)
        privacy_policy_url = "https://${config.vars.FQDN}/privacy";
        terms_of_service_url = "https://${config.vars.FQDN}/tos";
        contact_email = config.vars.contactEmail;
        enable_caddy_on_demand_tls = false; # cloudflare terminates TLS and the tunnel is the only ingress
        invite_code_required = true;
      };

      # local postgres is shared, so keep this pool small
      database = {
        max_connections = 20;
        min_connections = 2;
      };

      storage.repo_backend = "postgres"; # tranquil-store is still experimental

      email = {
        from_address = "noreply@vme.moe";
        smarthost = {
          host = "smtp.mx.cloudflare.net";
          port = 465;
          tls = "implicit";
        };
      };

      sso.oidc = {
        issuer = "https://${config.apps."auth".hostname}";
        display_name = "Pocket ID";
      };
    };
  };

  # TODO: upstream?
  systemd.services.tranquil-pds.serviceConfig.ReadWritePaths = [ dataDir ]; # blobs live on external disk
  systemd.services.tranquil-pds.restartTriggers = [
    config.environment.etc."tranquil-pds/config.toml".source
  ];
  sops.secrets."tranquil-pds-env".restartUnits = [ "tranquil-pds.service" ];
}
