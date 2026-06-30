{
  config,
  lib,
  pkgs,
  ...
}:
let
  nix-search-src = pkgs.fetchFromGitHub {
    owner = "0xferrous";
    repo = "agent-stuff";
    rev = "6f4c819eaaad22c9dd86b5e0cf920952e39de6a1";
    hash = "sha256-OeVS9NSTZbMDUObfnaTaJioQtnE2nbdhwD2IwLnBSJo=";
  };
in

{
  programs.mcp = {
    enable = true;
    servers = {
      things = {
        command = lib.getExe' config.programs.uv.package "uvx";
        args = [ "things-mcp" ];
      };
      strongbox = {
        command = "/Applications/Strongbox.app/Contents/MacOS/strongbox-mcp";
      };
      # logseq = {
      #   url = "https://logseq.localhost";
      #   headers = {
      #     Authorization = "Bearer YOUR_LOGSEQ_API_TOKEN";
      #   };
      # };
    };
  };

  sops.templates."morpheus-key".content = config.sops.placeholder.morpheus; # key file for morpheus to load via {file:}
  programs.opencode = {
    enable = true;
    mutableSettings = false;
    enableMcpIntegration = true;
    context = ./AGENTS.md;
    settings = lib.recursiveUpdate (builtins.fromJSON (builtins.readFile ./opencode.json)) {
      providers.morpheus.settings.apiKey = "{file:${config.sops.templates."morpheus-key".path}}";
    };
    skills = {
      nix-search = "${nix-search-src}/skills/nix-search/SKILL.md";
    };
  };

  home.file.".gemini/antigravity-cli/settings.json".force = true;
  programs.antigravity-cli = {
    enable = true;
    enableMcpIntegration = true;
    context = {
      GEMINI = lib.readFile ./AGENTS.md;
    };
    skills = {
      find-docs = ./skills/find-docs;
      nix-search = "${nix-search-src}/skills/nix-search";
    };
    settings = {
      colorScheme = "terminal";
      altScreenMode = "always";
      toolPermission = "proceed-in-sandbox";
      artifactReviewPolicy = "asks-for-review";
      notifications = true;
      showTips = true;
      showFeedbackSurvey = false;
      editor = lib.getExe pkgs.nvim;
      allowNonWorkspaceAccess = false;
      enableTerminalSandbox = true;
      enableTelemetry = false;
      verbosity = "high";
      runningLightSpeed = "medium";
      model = "Gemini 3.8 Flash (High)";
      useG1Credits = true;
    };
  };

  services.ollama = {
    enable = true;
  };

  sops.templates.".reasonix-env".content = ''
    DEEPSEEK_API_KEY=${config.sops.placeholder.deepseek}
  '';
  xdg.configFile."reasonix/.env".source =
    config.lib.file.mkOutOfStoreSymlink
      config.sops.templates.".reasonix-env".path;

  home.sessionVariables = {
    REASONIX_HOME = "${config.xdg.configHome}/reasonix";
  };
  home.packages = with pkgs; [
    reasonix
  ];
}
