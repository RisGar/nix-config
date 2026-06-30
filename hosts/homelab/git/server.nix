{
  config,
  pkgs,
  yumak,
  ...
}:
# TODO: remove when pr gets merged
let
  knotStatic = yumak.packages.${pkgs.stdenv.hostPlatform.system}.knot-static.overrideAttrs (old: {
    buildInputs = (
      (old.buildInputs or [ ])
      ++ [
        pkgs.aws-lc
        pkgs.zstd
      ]
    );
  });
in
{
  apps."git" = {
    port = 5555;
    ipv6 = true;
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
    package = knotStatic;
    owner = "did:plc:mfihrp3su3tfvttzjzzzolqe";

    operatorKeys = config.users.users.rishab.openssh.authorizedKeys.keys;

    stateDir = "/mnt/external/knot-static";
    btrfsNoCompress = false; # /mnt/external is ext4

    environmentFile = config.sops.templates."knot-static-env".path;

    # its own nginx, which the outer Caddy proxies to (see `apps."git"` above)
    listen = "[::1]:${toString config.apps."git".port}";
    nginx.enable = false;

    settings.secrets.master_key_env = "KNOT_MASTER_KEY";
  };

  # TODO: remove when pr gets merged
  systemd.tmpfiles.rules = [
    "d ${config.services.knot-static.stateDir}/out 0755 ${config.services.knot-static.user} ${config.services.knot-static.group} -"
  ];

  # module expects logrotate to age logs them out
  services.logrotate.enable = true;

}
