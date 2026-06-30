{
  config,
  lib,
  pkgs,
  ...
}:
let
  appCfg = config.apps;

  vpnNetns = "vpn";
  vethHost = "10.200.200.1";
  vethNetns = "10.200.200.2";

  dataDir = "/mnt/external/Library";

  # `ip netns exec` applies /etc/netns/<ns>/resolv.conf, but
  # NetworkNamespacePath (used by transmission below) does not — hence this
  # declarative file plus the bind-mount in the transmission unit.
  resolvConf = "/etc/netns/${vpnNetns}/resolv.conf";
in
{
  environment.etc."netns/${vpnNetns}/resolv.conf".text = ''
    nameserver 103.86.96.100
    nameserver 103.86.99.100
  '';

  # 1. Setup the network namespace and veth pair for Caddy -> Transmission communication
  systemd.services.netns-vpn = {
    description = "VPN Network Namespace";
    before = [
      "nordvpn-connect.service"
      "transmission.service"
    ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [
      pkgs.iproute2
      pkgs.coreutils
      pkgs.gnugrep
    ];
    # Idempotent: each step checks for the object it creates, so the unit can be
    # re-run (restart or partial failure) instead of relying on blanket `|| true`,
    # which used to hide real errors.
    script = ''
      set -eu

      ip netns list | grep -qx '${vpnNetns}' || ip netns add '${vpnNetns}'
      ip netns exec '${vpnNetns}' ip link set lo up

      if ! ip link show veth-vpn > /dev/null 2>&1; then
        ip link add veth-vpn type veth peer name veth-host
      fi
      # the namespace end is still on the host unless it was moved already
      if ip link show veth-host > /dev/null 2>&1; then
        ip link set veth-host netns '${vpnNetns}'
      fi

      ip addr replace ${vethHost}/24 dev veth-vpn
      ip link set veth-vpn up

      ip netns exec '${vpnNetns}' ip addr replace ${vethNetns}/24 dev veth-host
      ip netns exec '${vpnNetns}' ip link set veth-host up
    '';
    preStop = ''
      ip link del veth-vpn || true
      ip netns del ${vpnNetns} || true
    '';
  };

  # NordVPN API token, read by the connect unit below
  sops.secrets."nordvpn" = { };

  # 2. Connect to NordVPN using WireGuard, injecting the interface into the namespace
  systemd.services.nordvpn-connect = {
    description = "connecting to best nordvpn server";
    after = [
      "netns-vpn.service"
      "network-online.target"
    ];
    wants = [
      "netns-vpn.service"
      "network-online.target"
    ];
    bindsTo = [ "netns-vpn.service" ];

    path = [
      pkgs.wireguard-tools
      pkgs.curl
      pkgs.jq
      pkgs.bash
      pkgs.coreutils
      pkgs.openresolv
      pkgs.iproute2
    ];

    script = ''
      set -euo pipefail
      TOKEN="$(cat ${config.sops.secrets.nordvpn.path})"
      B64_TOKEN="$(printf "token:%s" "$TOKEN" | base64 -w 0)"

      echo "Fetching credentials from NordVPN..."
      while true; do
        CREDS=$(curl -4 -sSf -H "User-Agent: NordApp Linux 6.0.1 Linux 6.16.3-200.fc42.x86_64" \
          "https://api.nordvpn.com/v1/users/services/credentials" \
          -H "Content-Type: application/json" \
          -H "Authorization: Basic $B64_TOKEN" || true)
        if [ -n "$CREDS" ]; then
          break
        fi
        echo "Network not ready, retrying in 5 seconds..."
        sleep 5
      done

      PRIVKEY=$(echo "$CREDS" | jq -r '.nordlynx_private_key')

      echo "Fetching best server..."
      # same retry treatment as the credentials: one API blip at boot used to
      # fail the whole unit
      while true; do
        SERVER=$(curl -4 -sSf "https://api.nordvpn.com/v1/servers/recommendations?limit=1&filters\[servers_groups\]\[identifier\]=legacy_p2p" || true)
        if [ -n "$SERVER" ] && [ "$(echo "$SERVER" | jq 'length')" != "0" ]; then
          break
        fi
        echo "Server list not available, retrying in 5 seconds..."
        sleep 5
      done
      SERVER_IP=$(echo "$SERVER" | jq -r '.[0].station')
      SERVER_PUBKEY=$(echo "$SERVER" | jq -r '.[0].technologies[] | select(.identifier=="wireguard_udp").metadata[] | select(.name=="public_key").value')

      # start from a clean slate inside the namespace only
      ip netns exec ${vpnNetns} ip link del nordlynx 2>/dev/null || true

      echo "Creating wireguard interface..."
      # Create wireguard interface on host so it uses host routing for encrypted packets
      ip link add nordlynx type wireguard

      # Move it to the namespace
      ip link set nordlynx netns ${vpnNetns}

      echo "Configuring wireguard inside namespace..."
      # Configure it inside the namespace
      ip netns exec ${vpnNetns} wg set nordlynx \
        private-key <(echo "$PRIVKEY") \
        peer "$SERVER_PUBKEY" \
        allowed-ips 0.0.0.0/0,::/0 \
        endpoint "$SERVER_IP:51820" \
        persistent-keepalive 25

      # The Address assigned by NordVPN is usually 10.5.0.2
      ip netns exec ${vpnNetns} ip addr replace 10.5.0.2/32 dev nordlynx
      ip netns exec ${vpnNetns} ip link set nordlynx up

      echo "Setting default route..."
      # Route all traffic in the namespace through the VPN
      ip netns exec ${vpnNetns} ip route replace default dev nordlynx

      echo "WireGuard is up."
    '';

    preStop = ''
      ip netns exec ${vpnNetns} ip link del nordlynx || true
    '';

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # a failed connect (API hiccup, Nord outage) must not leave transmission
      # bound to a dead tunnel until the next boot
      Restart = "on-failure";
      RestartSec = "30s";
    };
  };

  # 2b. Watchdog: WireGuard often stays "up" after the handshake dies (server
  # deauth, NAT timeout) and then transmission simply cannot reach peers.
  # Restarting nordvpn-connect restarts transmission too, via bindsTo.
  systemd.services.nordvpn-watchdog = {
    description = "Restart the NordVPN tunnel when the WireGuard handshake is stale";
    after = [ "nordvpn-connect.service" ];
    serviceConfig.Type = "oneshot";
    path = [
      pkgs.iproute2
      pkgs.wireguard-tools
      pkgs.gawk
      pkgs.systemd
      pkgs.coreutils
    ];
    script = ''
      set -eu
      hs=$(ip netns exec ${vpnNetns} wg show nordlynx latest-handshakes 2>/dev/null \
        | awk '{ print $2 }' | sort -n | tail -1 || true)
      if [ -z "''${hs:-}" ]; then
        echo "no handshake recorded, restarting the tunnel"
        systemctl restart nordvpn-connect.service
        exit 0
      fi
      age=$(( $(date +%s) - hs ))
      if [ "$age" -gt 300 ]; then
        echo "last handshake was ''${age}s ago, restarting the tunnel"
        systemctl restart nordvpn-connect.service
      fi
    '';
  };

  systemd.timers.nordvpn-watchdog = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "10min";
      OnUnitActiveSec = "5min";
    };
  };

  # 3. Setup Transmission on the host but constrain it to the VPN namespace
  services.transmission = {
    enable = true;

    downloadDirPermissions = "2775";

    settings = {
      download-dir = dataDir;

      incomplete-dir = "${dataDir}/.incomplete";
      incomplete-dir-enabled = true;

      # Bind to all interfaces inside the namespace
      rpc-bind-address = "0.0.0.0";
      rpc-port = appCfg."torrent".port;

      # allow Caddy's domain
      rpc-host-whitelist = config.apps."torrent".hostname;

      rpc-whitelist-enabled = true;
      rpc-whitelist = "127.0.0.1,${vethHost}"; # allow localhost and host proxy

      encryption = 2; # strictly require encrypted peer connections
      lpd-enabled = false; # prevent multicast spam on your local network
    };
  };

  systemd.services.transmission-setup.unitConfig.RequiresMountsFor = [ dataDir ];

  systemd.services.transmission = {
    wants = [ "transmission-setup.service" ];
    after = [
      "nordvpn-connect.service"
      "transmission-setup.service"
    ];
    bindsTo = [ "nordvpn-connect.service" ];
    serviceConfig = {
      NetworkNamespacePath = "/var/run/netns/${vpnNetns}";
      BindReadOnlyPaths = [ "${resolvConf}:/etc/resolv.conf" ];
    };
  };

  apps."torrent" = rec {
    port = 9091;
    content = ''
      @has_auth {
        header Authorization Basic*
      }

      handle @has_auth {
        # the argon2id hash lives in sops (TORRENT_BASIC_AUTH_HASH) and is read
        # through services.caddy.environmentFile — a password verifier has no
        # business being committed to the repository
        basic_auth {
          rishab {env.TORRENT_BASIC_AUTH_HASH}
        }
        reverse_proxy ${vethNetns}:${toString port}
      }

      handle {
        import oidc_admin
        reverse_proxy ${vethNetns}:${toString port}
      }
    '';
  };
}
