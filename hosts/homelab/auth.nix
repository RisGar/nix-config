{
  config,
  ...
}:
let
  socket = "/run/pocket-id/pocket-id.sock";
in
{

  sops.secrets."pocket-id" = { };

  services.pocket-id = {
    enable = true;
    settings = {
      ANALYTICS_DISABLED = true;
      APP_URL = "https://${config.apps."auth".hostname}";
      TRUST_PROXY = true;
      SYSTEMD_SOCKET = true;
    };
    environmentFile = config.sops.secrets.pocket-id.path;
  };

  systemd.sockets.pocket-id = {
    wantedBy = [ "sockets.target" ];
    listenStreams = [ socket ];
    socketConfig = {
      SocketUser = "caddy";
      SocketGroup = "caddy";
      SocketMode = "0660";
      RuntimeDirectory = "pocket-id";
    };
  };

  apps."auth" = {
    inherit socket;
  };

}
