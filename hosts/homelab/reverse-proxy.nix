{
  config,
  lib,
  pkgs,
  ...
}:
let
  FQDN = config.vars.FQDN; # allow bypassing to submodule
  oidcSnippets = {
    authenticated = "oidc_auth";
    admin = "oidc_admin";
  };
in
{
  options.apps = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, name, ... }: {
          options = {
            hostname = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = "${name}.${FQDN}";
            };
            port = lib.mkOption {
              type = lib.types.nullOr lib.types.port;
              default = null;
            };
            socket = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
            };
            ipv6 = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = ''
                Reach the upstream over IPv6 loopback (`[::1]`) instead of IPv4
                (`127.0.0.1`). Set this for services that bind `::1` only, such as
                anything left on its module's default bind address. Ignored when
                `content` is set explicitly.
              '';
            };
            aliases = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = ''
                Extra hostnames served by this vhost, wildcards included. Use it
                instead of a second `apps` entry when two names share a backend.
                Plain hostnames only: the scheme-less form is added, see the Caddy
                vhost below.
              '';
            };
            access = lib.mkOption {
              type = lib.types.enum [
                "public"
                "authenticated"
                "admin"
              ];
              default = "public";
              description = ''
                Who may reach this vhost.

                - `public`: no `oidc` handler is added, `content` is served as is.
                  Use this for apps that make their own per-request auth decisions.
                - `authenticated`: any signed-in Pocket ID user.
                - `admin`: only members of the Pocket ID `admin` group.

                Authentication happens in-process via the caddy-oidc plugin, so
                `admin` always implies `authenticated`.
              '';
            };
            content = lib.mkOption {
              type = lib.types.str;
              default =
                if config.port != null then
                  "reverse_proxy ${if config.ipv6 then "[::1]" else "127.0.0.1"}:${toString config.port}"
                else if config.socket != null then
                  "reverse_proxy unix/${config.socket}"
                else
                  "";
            };
          };

        }
      )
    );
    default = { };
  };

  config = {
    vars.FQDN = "rishab.org";
    vars.contactEmail = "privacy@${config.vars.FQDN}";

    sops.secrets."caddy-oidc" = {
      owner = "caddy";
    };

    services.caddy = {
      enable = true;
      package = pkgs.caddy.withPlugins {
        plugins = [ "github.com/relvacode/caddy-oidc@v0.4.3" ];
        hash = "sha256-m72US17aafokmlnzU9c2Wt7TDs1ljRwOKQxXRimjxMc=";
      };
      environmentFile = config.sops.secrets.caddy-oidc.path;
      globalConfig = ''
        auto_https off
        metrics
        servers {
          trusted_proxies_unix
        }

        oidc {
          issuer https://${config.apps."auth".hostname}
          client_id ${"42d56c29-497e-4896-81af-bc2a23144434"}
          client_secret {env.OIDC_CLIENT_SECRET}
          scope openid email profile groups
          username preferred_username
          protected_resource_metadata off

          authenticate cookie {
            name caddy_session
            secret {env.OIDC_COOKIE_SECRET}
            domain ${FQDN}
            same_site lax
            claim groups
            max_age 168h
          }
        }
      '';
      extraConfig = ''
        # Any authenticated Pocket ID user.
        (oidc_auth) {
          oidc {
            allow {
              user *
            }
          }
        }

        # Members of the `admin` group only. Anything else (including anonymous
        # visitors, who trip the implicit deny and get redirected to Pocket ID)
        # is rejected.
        (oidc_admin) {
          oidc {
            allow {
              user *
              claim groups admin
            }
          }
        }
      '';
      virtualHosts =
        let
          hostsWithNames = lib.filterAttrs (n: v: v.hostname != null) config.apps;
        in
        lib.mapAttrs' (
          name: site:
          lib.nameValuePair "http://${site.hostname}" {
            # the scheme matters: a bare address would make caddy treat this site
            # as HTTPS and flip the whole unix-socket listener to TLS, which breaks
            # every plaintext request from cloudflared
            serverAliases = map (alias: "http://${alias}") site.aliases;
            listenAddresses = [ "unix//run/caddy/caddy.sock|0660" ];
            extraConfig = ''
              ${lib.optionalString (site.access != "public") "import ${oidcSnippets.${site.access}}"}
              ${site.content}
            '';
          }
        ) hostsWithNames;
    };

    apps = {
      "test" = {
        access = "authenticated";
        content = ''
          respond "Hello {http.auth.user.id}." 200
        '';
      };
      "proxmox" = {
        access = "admin";
        content = ''
          reverse_proxy https://192.168.178.25:8006 {
            transport http {
              tls_insecure_skip_verify
            }
          }
        '';
      };
    };

    sops.secrets."cloudflared-creds" = {
      owner = "cloudflared";
    };

    services.cloudflared = {
      enable = true;
      tunnels = {
        "homelab-tunnel" = {
          credentialsFile = config.sops.secrets.cloudflared-creds.path;
          default = "unix:/run/caddy/caddy.sock";
          ingress = {
            "ssh.${config.vars.FQDN}" = "ssh://localhost:22";
          };
        };
      };
    };

    systemd.services.caddy.serviceConfig.RuntimeDirectory = "caddy";
    systemd.services.cloudflared-tunnel-homelab-tunnel.serviceConfig.SupplementaryGroups = [ "caddy" ];

    assertions = [
      {
        assertion =
          let
            vhosts = lib.attrValues config.apps;
            portValues = lib.map (v: lib.toString v.port) (lib.filter (v: v.port != null) vhosts);
            uniquePorts = lib.unique portValues;
          in
          lib.length portValues == lib.length uniquePorts;
        message = "overlapping ports detected in config.apps! please ensure all ports are unique.";
      }
      {
        assertion =
          let
            vhosts = lib.attrValues config.apps;
          in
          builtins.all (
            app:
            if app.port != null then
              app.socket == null
            else if app.socket != null then
              app.port == null
            else
              true
          ) vhosts;
        message = "port and socket declared at the same time in config.apps! please only declare one of them.";
      }
    ];
  };
}
