{
  config,
  ...
}:
{

  sops.secrets."anilist-mal-sync" = { };

  services.anilist-mal-sync = {
    enable = true;
    environmentFile = config.sops.secrets."anilist-mal-sync".path;
    media = "all";
    favorites = true;
    reverseDirection = true;
  };
}
