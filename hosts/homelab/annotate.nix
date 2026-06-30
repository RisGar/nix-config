{
  config,
  ...
}:
let
  proDids = [ "did:plc:mfihrp3su3tfvttzjzzzolqe" ]; # gets pro features
in
{
  apps."annotate" = {
    port = 8080;
  };

  sops.secrets."margin/token-encryption-key" = { };
  sops.templates."margin-env".content = ''
    TOKEN_ENCRYPTION_KEY=${config.sops.placeholder."margin/token-encryption-key"}
  '';

  services.margin = {
    enable = true;
    port = config.apps."annotate".port;
    baseUrl = "https://${config.apps."annotate".hostname}";
    environmentFile = config.sops.templates."margin-env".path;
    inherit proDids;
  };

}
