{
  config,
  lib,
  pkgs,
  ...
}:
let
  model = "qwen3.5:4b";
  storageRoot = "/mnt/external/papra";
  dataDir = "/mnt/external/docs";

in
{
  services.samba = {
    enable = true;
    usershares.enable = true;
    openFirewall = true;
    settings = {
      "tm_share" = {
        "path" = "/mnt/external/TimeMachine";
        "valid users" = "rishab";
        "public" = "no";
        "writeable" = "yes";
        "fruit:aapl" = "yes";
        "fruit:time machine" = "yes";
        "fruit:time machine max size" = "1T";
        "vfs objects" = "catia fruit streams_xattr";
      };
    };
  };

  # seed the passdb from sops on every activation as there is no declarative option in `services.samba`
  system.activationScripts.init_smbpasswd.text = ''
    password="$(cat ${config.sops.secrets.user-rishab.path})"
    printf '%s\n' "$password" "$password" | ${lib.getExe' pkgs.samba "smbpasswd"} -sa rishab
  '';

  services.ollama = {
    enable = true;
    syncModels = true; # declarative models
    loadModels = [ model ];
  };

  apps."files" = {
    port = config.services.papra.environment.PORT;
  };

  sops.secrets."papra/auth-secret" = { };
  sops.secrets."papra/oidc-client-secret" = { };

  sops.templates."papra" = {
    content = ''
      AUTH_SECRET=${config.sops.placeholder."papra/auth-secret"}
      AUTH_PROVIDERS_CUSTOMS=${
        builtins.toJSON [
          {
            providerId = "pocket-id";
            providerName = "Pocket ID";
            discoveryUrl = "https://${config.apps."auth".hostname}/.well-known/openid-configuration";
            clientId = "6c78ee8b-14c3-4fc5-b586-28d361e66abd";
            clientSecret = config.sops.placeholder."papra/oidc-client-secret";
            scopes = [
              "openid"
              "email"
              "profile"
              "groups"
            ];
            pkce = true;
          }
        ]
      }
    '';
  };

  services.papra = {
    enable = true;
    environmentFiles = [ config.sops.templates."papra".path ];

    environment = {
      APP_BASE_URL = "https://${config.apps."files".hostname}";
      SERVER_HOSTNAME = "127.0.0.1";

      AUTH_IP_ADDRESS_HEADERS = "cf-connecting-ip,x-forwarded-for";

      AUTH_PROVIDERS_EMAIL_IS_ENABLED = false;
      AUTH_IS_PASSWORD_RESET_ENABLED = false;

      DOCUMENTS_CONTENT_EXTRACTION_ENABLED = true;
      CONTENT_EXTRACTION_STRATEGY = "internal"; # bundled tesseract

      DOCUMENT_STORAGE_DRIVER = "filesystem";
      DOCUMENT_STORAGE_FILESYSTEM_ROOT = "${storageRoot}/local-documents";

      AI_IS_ENABLED = false;
      AI_CREDITS_IS_ENABLED = false; # no metering for self-hosting
      OLLAMA_BASE_URL = "http://${config.services.ollama.host}:${toString config.services.ollama.port}/v1";
      AI_DEFAULT_MODEL = "ollama://${model}";
      AUTO_TAGGING_ENABLED = false;
      AUTO_TAGGING_MODEL = "ollama://${model}";
    };
  };

  systemd.services.papra.unitConfig.RequiresMountsFor = [ storageRoot ];

  apps."docs" = {
    port = config.services.paperless.port;
    ipv6 = true;
  };

  sops.secrets."paperless/admin-password" = { };
  sops.secrets."paperless/oidc-client-secret" = { };

  sops.templates."paperless-oidc" = {
    content = ''
      PAPERLESS_APPS=allauth.socialaccount.providers.openid_connect
      PAPERLESS_SOCIALACCOUNT_PROVIDERS=${
        builtins.toJSON {
          openid_connect = {
            SCOPE = [
              "openid"
              "profile"
              "email"
              "groups"
            ];
            OAUTH_PKCE_ENABLED = true;
            APPS = [
              {
                provider_id = "pocket-id";
                name = "Pocket ID";
                client_id = "1968b750-4ee0-4308-80af-fe824e645631";
                secret = config.sops.placeholder."paperless/oidc-client-secret";
                settings.server_url = "https://${config.apps."auth".hostname}";
              }
            ];
          };
        }
      }
    '';
  };

  services.gotenberg.port = 3001;

  services.paperless = {
    enable = true;
    address = "::1";
    domain = config.apps."docs".hostname;

    # SSO settings that are not secrets (the provider JSON is in the sops template)
    environmentFile = config.sops.templates."paperless-oidc".path;
    mediaDir = dataDir;
    database.createLocally = true;
    passwordFile = config.sops.secrets."paperless/admin-password".path;

    tesseractLanguages = null; # keeps packages substitutable (no manual build)

    # office documents and e-mails through the bundled tika + gotenberg.
    configureTika = true;

    settings = {
      PAPERLESS_OCR_LANGUAGE = "deu+eng";
      PAPERLESS_TIME_ZONE = "Europe/Berlin";

      PAPERLESS_CONSUMER_DISABLE = true; # documents come in through the upload UI only

      PAPERLESS_DISABLE_REGULAR_LOGIN = true;
      PAPERLESS_REDIRECT_LOGIN_TO_SSO = true;

      PAPERLESS_ADMIN_USER = "RisGar";
      PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP = "admin";
      PAPERLESS_SOCIAL_ACCOUNT_SYNC_STAFF_GROUP = "admin";
    };
  };
}
