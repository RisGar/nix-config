{
  config,
  lib,
  pkgs,
  ...
}:
let
  pkg = pkgs.callPackage ../../pkgs/anilist-mal-sync.nix { };
  stateDir = "/var/lib/anilist-mal-sync";
  cacheDir = "/var/cache/anilist-mal-sync";
in
{
  environment.systemPackages = [ pkg ];

  sops.secrets."anilist-mal-sync" = { };

  systemd.services.anilist-mal-sync = {
    description = "AniList and MyAnimeList sync";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];

    environment = {
      XDG_CONFIG_HOME = "/var/lib"; # unmapped.json uses UserConfigDir directly
      TOKEN_FILE_PATH = "${stateDir}/token.json";
      MAPPINGS_FILE_PATH = "${stateDir}/mappings.yaml";
      OFFLINE_DATABASE_CACHE_DIR = "${cacheDir}/aod-cache";
      HATO_API_CACHE_DIR = "${cacheDir}/hato-cache";
      MANGABAKA_API_CACHE_DIR = "${cacheDir}/mangabaka-cache";
      JIKAN_API_CACHE_DIR = "${cacheDir}/jikan-cache";
    };

    serviceConfig = {
      Type = "simple";
      DynamicUser = true;
      StateDirectory = "anilist-mal-sync";
      StateDirectoryMode = "0750";
      CacheDirectory = "anilist-mal-sync";
      CacheDirectoryMode = "0750";
      EnvironmentFile = config.sops.secrets."anilist-mal-sync".path;
      ExecStart = lib.escapeShellArgs [
        (lib.getExe pkg)
        "watch"
        "--once"
        "--interval"
        "6h"
        "--reverse-direction"
        "--all"
        "--favorites"
      ];
      Restart = "on-failure";
      RestartSec = "1min";

      ProtectHome = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
    };
  };
}
