{
  config,
  direnv-instant,
  lib,
  nix-index-database,
  pkgs,
  sops-nix,
  stylix,
  zen-browser,
  nixpkgs-overlay,
  ...
}:
{
  imports = [
    sops-nix.homeModules.sops
    nix-index-database.homeModules.default
    direnv-instant.homeModules.direnv-instant
    stylix.homeModules.stylix
    zen-browser.homeModules.twilight
    nixpkgs-overlay.homeManagerModules.default

    ./agents
    ./browser
    ./colours
    ./fetch
    ./files
    ./fonts
    ./fuzzy
    ./langs
    ./launcher
    ./mail
    ./pdf
    ./shell
    ./sign
    ./ssh
    ./tmux
    ./vcs
    ./wm
    ./media
  ];

  options = {
    vars = lib.mkOption { };
  };

  config = {
    home.username = "rishab";

    home.stateVersion = "26.11";

    programs.home-manager.enable = true;

    # old behaviour of linking instead of copying into Applications folder
    targets.darwin.linkApps.enable = true;
    targets.darwin.copyApps.enable = false;

    sops = {
      age.sshKeyPaths = [ "${config.home.homeDirectory}/.ssh/sops" ];
      defaultSopsFile = "${config.vars.systemFlake}/hosts/macbook/secrets.yaml";
      secrets = {
        context7 = { };
        openrouter = { };
        deepseek = { };
        morpheus = { };
      };
    };

    vars.systemFlake = "/private/etc/nix-darwin";
    vars.hostname = "Rishabs-MacBook-Pro";

    home.packages = with pkgs; [
      bear
      # stirling-pdf
      # xquartz # TODO
      # zotero # TODO: crashes
      airdrop-cli
      aldente
      babelfish
      beamMinimal29Packages.erlang # for gleescript
      bun
      clang
      clang-manpages
      cloudflared
      csvlens
      ctx7
      doomrunner
      ffmpeg
      ghostty-bin
      grandperspective
      gzdoom
      http-server
      iproute2mac
      julia-bin
      just
      keka
      libqalculate
      lightning-matrix-client
      localsend
      logseq_2
      man-pages
      man-pages-posix
      mediainfo
      mole-cleaner
      mosh
      nerdfont-cheatsheet
      nix-output-monitor
      nix-tree
      nixd
      nixfmt
      nixln-edit
      nixos-rebuild
      numi
      nvim
      obsidian # TODO: home manager
      osu-lazer-bin
      pdfarranger
      pdfcraft
      pdftk
      pkgconf
      poppler-utils
      presenterm
      print-cli-rs
      prismlauncher
      raycast
      shottr
      signal-desktop
      sops
      spotify
      suspicious-package
      texliveFull
      tlrc
      tokei
      typst
      virt-viewer
      vorssaint
      wakatime-cli
      wget
      whatsapp-for-mac
      xz
    ];

    programs.btop = {
      enable = true;
      settings = {
        vim_keys = true;
      };
    };

    programs.zoxide = {
      enable = true;
    };

    programs.yt-dlp = {
      enable = true;
    };

    programs.bat = {
      enable = true;
    };

    programs.fd = {
      enable = true;
    };

    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;
    };

    programs.direnv-instant = {
      enable = true;
    };

    programs.ripgrep = {
      enable = true;
    };

    programs.jq = {
      enable = true;
    };

    programs.aria2 = {
      enable = true;
    };

    programs.vesktop = {
      enable = true;
    };

    gtk = {
      enable = true;
      colorScheme = "dark";
    };

    xdg.configFile."ghostty/config".text = builtins.readFile ./terminal/ghostty-config;

    programs.nh = {
      enable = true;
      darwinFlake = config.vars.systemFlake;
    };

    programs.spotify-player = {
      enable = true;
      settings = {
        enable_audio_visualization = true;
        enable_media_control = true;
        border_type = "Rounded";
        enable_mouse_scroll_volume = false;
        play_icon = " ";
        pause_icon = " ";
        liked_icon = " ";
        device = {
          audio_cache = true;
          normalization = true;
          autoplay = true;
        };
      };
    };

    programs.eza = {
      enable = true;
      colors = "always";
      icons = "always";
      git = true;

      extraOptions = [
        "--classify=always"
        "--group-directories-first"
      ];
    };

    programs.halloy = {
      # enable = true;
    };

    # Disable warning
    programs.man.generateCaches = false;

    xdg.configFile."caddy/Caddyfile".text = ''
      dns.localhost {
          reverse_proxy localhost:6969
      }

      logseq.localhost {
          revserse_proxy localhost:12315
      }
    '';
    launchd.agents.caddy = {
      enable = true;
      config = {
        ProgramArguments = lib.strings.splitString " " "${lib.getExe pkgs.caddy} run --config ${config.xdg.configHome}/caddy/Caddyfile --adapter caddyfile";
        RunAtLoad = true;
        KeepAlive = true;

        StandardOutPath = "${config.home.homeDirectory}/Library/Logs/caddy.out.log";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/caddy.err.log";
      };
    };

    services.drs150-bridge = {
      enable = true;
    };
  };
}
