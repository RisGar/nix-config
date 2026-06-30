{
  description = "nix-darwin and nixos system flake";

  outputs =
    {
      sops-nix,
      direnv-instant,
      disko,
      home-manager,
      homebrew-cask,
      homebrew-core,
      lix-module,
      nix-darwin,
      nix-homebrew,
      nix-index-database,
      nixpkgs,
      nixpkgs-overlay,
      self,
      stylix,
      zen-browser,
      tangled,
      tranquil,
      yumak,
      ...
    }:
    let
      nixpkgs-patched =
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        pkgs.runCommand "nixpkgs-patched"
          {
            nativeBuildInputs = [ pkgs.git ];
          }
          ''
            cp -R ${nixpkgs} $out
            chmod -R u+w $out
            cd $out
            ${nixpkgs.lib.concatMapStringsSep "\n" (
              patch: "git apply --whitespace=nowarn ${nixpkgs.lib.escapeShellArg "${patch}"}"
            ) (nixpkgs.lib.filesystem.listFilesRecursive ./patches)}
          '';
    in
    {
      legacyPackages."aarch64-darwin" = self.darwinConfigurations."Rishabs-MacBook-Pro".pkgs;
      legacyPackages."x86_64-linux" = self.nixosConfigurations."Rishabs-Homelab".pkgs;

      # $ sudo -i darwin-rebuild build --flake .#Rishabs-MacBook-Pro
      darwinConfigurations."Rishabs-MacBook-Pro" = nix-darwin.lib.darwinSystem {
        modules = [
          home-manager.darwinModules.default
          nix-homebrew.darwinModules.default
          sops-nix.darwinModules.sops
          lix-module.darwinModules.default

          ./hosts/macbook

          {
            nixpkgs.source = nixpkgs-patched "aarch64-darwin";
            nix.registry.nixpkgs.flake = nixpkgs; # pin flake so nix3 commands use system nixpkgs
            nix.nixPath = [ "nixpkgs=${nixpkgs.outPath}" ]; # pin nix path so nix2 commands use system nixpkgs

            nix.registry.config.flake = self; # make it available to use overlay packages in nix3 commands

            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              users."rishab" = ./home/rishab;
              backupFileExtension = "bak";

              extraSpecialArgs = {
                inherit
                  self
                  stylix
                  sops-nix
                  direnv-instant
                  nix-index-database
                  nixpkgs-overlay
                  zen-browser
                  disko
                  ;
              };
            };

            nix-homebrew = {
              enable = true;
              enableRosetta = false;
              user = "rishab";
              autoMigrate = true;
              taps = {
                "homebrew/homebrew-core" = homebrew-core;
                "homebrew/homebrew-cask" = homebrew-cask;
              };
              mutableTaps = false;
            };
          }

        ];
        specialArgs = {
          inherit
            sops-nix
            self
            nixpkgs-overlay
            ;
        };
      };

      nixosConfigurations."Rishabs-Homelab" = nixpkgs.lib.nixosSystem {
        modules = [
          nixpkgs-overlay.nixosModules.default
          disko.nixosModules.default
          sops-nix.nixosModules.sops
          tangled.nixosModules.spindle
          tranquil.nixosModules.default
          yumak.nixosModules.knot-static

          {
            nixpkgs.overlays = [
              nixpkgs-overlay.overlays.default
            ];
          }

          ./hosts/homelab
        ];
        specialArgs = {
          inherit tangled yumak;
        };
      };

      nixosConfigurations."study-usb" = nixpkgs.lib.nixosSystem {
        modules = [
          ./hosts/study-usb
        ];
        specialArgs = {
        };
      };

    };

  inputs = {
    nixpkgs = {
      url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-homebrew = {
      url = "github:zhaofengli/nix-homebrew";
    };
    disko = {
      url = "github:nix-community/disko/pull/1277/head"; # TODO: wait for merge
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    direnv-instant = {
      url = "github:Mic92/direnv-instant";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nixpkgs-overlay = {
      url = "git+https://tangled.org/did:plc:2d23bmijyqrinjqzsss3kt4l?ref=main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lix = {
      url = "https://git.lix.systems/lix-project/lix/archive/main.tar.gz";
      flake = false;
    };
    lix-module = {
      url = "https://git.lix.systems/lix-project/nixos-module/archive/main.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.lix.follows = "lix";
    };
    tangled = {
      url = "git+https://tangled.org/did:plc:j5hmlfdrwkvtxm7cjmu7j2is?ref=master"; # TODO: pin to 1.20.3 when it releases
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tranquil = {
      url = "git+https://tangled.org/tranquil.farm/tranquil-pds?ref=v0.10.0";
    };
    yumak = {
      url = "git+https://tangled.org/did:plc:amxsvho4opuwe53msnkbwa5j?ref=main";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fenix.inputs.nixpkgs.follows = "nixpkgs";
    };

    # Homebrew taps
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
  };
}
