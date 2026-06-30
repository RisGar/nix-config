{
  config,
  lib,
  ...
}:
{
  apps."recipes" = {
    port = 8082;
    ipv6 = true;
  };

  sops.secrets."mealie" = { };

  services.mealie = {
    enable = true;
    listenAddress = "::1";
    port = config.apps."recipes".port;

    # EnvironmentFile providing OIDC_CLIENT_SECRET (sops key `mealie`).
    credentialsFile = config.sops.secrets.mealie.path;

    settings = {
      BASE_URL = "https://${config.apps."recipes".hostname}";

      # no local accounts, Pocket ID only
      ALLOW_SIGNUP = "false";
      ALLOW_PASSWORD_LOGIN = "false";

      OIDC_AUTH_ENABLED = "true";
      OIDC_SIGNUP_ENABLED = "true";
      OIDC_CONFIGURATION_URL = "https://${config.apps."auth".hostname}/.well-known/openid-configuration";
      OIDC_CLIENT_ID = "9e46b760-3038-4dd4-a20f-9b3b6fb4cbac";
      OIDC_PROVIDER_NAME = "Pocket ID";
      OIDC_AUTO_REDIRECT = "true";
      OIDC_ADMIN_GROUP = "admin";
      OIDC_GROUPS_CLAIM = "groups";
      OIDC_USER_CLAIM = "preferred_username";
      OIDC_REMEMBER_ME = "true";
    };
  };
}
