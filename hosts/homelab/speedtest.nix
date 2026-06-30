{ config, ... }: {
  apps."speed" = {
    port = config.services.librespeed.settings.listen_port;
    ipv6 = true;
    access = "authenticated";
  };

  services.librespeed = {
    enable = true;
    domain = config.apps."speed".hostname;
    settings = {
      bind_address = "::1";
    };
    frontend = {
      enable = true;
      useNginx = false;
      contactEmail = config.vars.contactEmail;
    };
  };
}
