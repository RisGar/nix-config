{
  config,
  ...
}:
let
  cfg = config.apps."bookmarks";
in
{
  apps."bookmarks" = {
    port = 3000;
  };

  sops.secrets."karakeep/oidc-client-secret" = { };

  sops.templates."karakeep-env" = {
    content = ''
      OAUTH_CLIENT_SECRET=${config.sops.placeholder."karakeep/oidc-client-secret"}
    '';
  };

  services.karakeep = {
    enable = true;
    environmentFile = config.sops.templates."karakeep-env".path;

    extraEnvironment = {
      PORT = toString cfg.port;
      NEXTAUTH_URL = "https://${cfg.hostname}";
      AUTH_TRUSTED_ORIGINS = ""; # only allow default hostname
      DISABLE_NEW_RELEASE_CHECK = "true";

      # no local accounts, Pocket ID only
      DISABLE_PASSWORD_AUTH = "true";
      OAUTH_AUTO_REDIRECT = "true";
      OAUTH_PROVIDER_NAME = "Pocket ID";
      OAUTH_WELLKNOWN_URL = "https://${config.apps."auth".hostname}/.well-known/openid-configuration";
      OAUTH_SCOPE = "openid email profile";

      OAUTH_CLIENT_ID = "723ea23e-4434-43a7-ae3c-40ea0f3a745b";

      DB_WAL_MODE = "true"; # "There's no reason why you shouldn't set this to true"
    };
  };
}
