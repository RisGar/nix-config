{
  config,
  pkgs,
  lib,
  ...
}:
let
  ssh_agent_sock = "${config.home.homeDirectory}/.strongbox/agent.sock";
  # ssh_agent_sock = "${config.home.homeDirectory}/Library/Containers/com.maxgoedjen.Secretive.SecretAgent/Data/socket.ssh";
in
{

  home.file.".strongbox/agent.sock".source = config.lib.file.mkOutOfStoreSymlink (
    config.home.homeDirectory + "/Library/Group Containers/group.strongbox.mac.mcguill/agent.sock"
  );

  home.sessionVariables."SSH_AUTH_SOCK" = ssh_agent_sock;

  programs.ssh = {
    enable = true;
    package = pkgs.openssh;
    enableDefaultConfig = false;
    settings = {
      "Host *" = {
        IdentityAgent = ssh_agent_sock;
        StrictHostKeyChecking = "accept-new";
      };

      "lxhalle" = {
        Hostname = "lxhalle.cit.tum.de";
        User = "gargr";
      };

      "homelab" = {
        Hostname = "ssh.rishab.org";
        User = "rishab";
        ProxyCommand = "${lib.getExe pkgs.cloudflared} access ssh --hostname %h";
        IdentityFile = "${config.home.homeDirectory}/.ssh/id_mldsa44_ed25519";
        IdentityAgent = "none";
        IdentitiesOnly = "yes";
      };

      "git.rishab.org" = {
        User = "git";
        ProxyCommand = "${lib.getExe pkgs.cloudflared} access ssh --hostname ssh.rishab.org";
        IdentityFile = "${config.home.homeDirectory}/.ssh/id_mldsa44_ed25519";
        IdentityAgent = "none";
        IdentitiesOnly = "yes";
      };

      "valhalla" = {
        Hostname = "valhalla.fs.tum.de";
        User = "garg";
      };

      "vps" = {
        Hostname = "85.215.138.48";
        User = "root";
      };

      "acn" = {
        Hostname = "testbed.acn.net.cit.tum.de";
        User = "u64829";
        Port = 10022;
      };
    };
  };
}
