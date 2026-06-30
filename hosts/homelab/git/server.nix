{
  config,
  pkgs,
  ...
}:
{
  apps."git" = {
    port = 5555;
  };

  sops.secrets."knot/master-key" = { };
  sops.templates."knot-static-env" = {
    content = ''
      KNOT_MASTER_KEY=${config.sops.placeholder."knot/master-key"}
    '';
    path = "${config.services.knot-static.stateDir}/master.env";
    owner = config.services.knot-static.user;
    mode = "0400";
  };

  services.knot-static = {
    enable = true;
    inherit (config.apps."git") hostname;

    user = "git";
    package = pkgs.knot-static;
    owner = "did:plc:mfihrp3su3tfvttzjzzzolqe";

    operatorKeys = config.users.users.rishab.openssh.authorizedKeys.keys;

    stateDir = "/mnt/external/knot-static";
    btrfsNoCompress = false; # /mnt/external is ext4

    environmentFile = config.sops.templates."knot-static-env".path;

    # knot-static hardcodes 127.0.0.1 internally
    listen = "127.0.0.1:${toString config.apps."git".port}";
    nginx.enable = false;

    settings.secrets.master_key_env = "KNOT_MASTER_KEY";
  };

  # TODO: remove when https://tangled.org/ptr.pet/yumak/pulls/4 gets merged
  systemd.tmpfiles.rules = [
    "d ${config.services.knot-static.stateDir}/out 0755 ${config.services.knot-static.user} ${config.services.knot-static.group} -"
  ];

  # module expects logrotate to age logs them out
  services.logrotate.enable = true;

}
