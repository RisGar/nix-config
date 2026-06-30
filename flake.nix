{
  description = "nix-darwin and nixos system flake";

  outputs =
    {
      nix-darwin,
      nixpkgs,
      nixpkgs-overlay,
      self,
      ...
    }:
    {
      legacyPackages."aarch64-darwin" = self.darwinConfigurations."Rishabs-MacBook-Pro".pkgs;
      legacyPackages."x86_64-linux" = self.nixosConfigurations."Rishabs-Homelab".pkgs;

      darwinConfigurations."Rishabs-MacBook-Pro" = nix-darwin.lib.darwinSystem {
        modules = [
          nixpkgs-overlay.darwinModules.default

          ./hosts/macbook

          {
            nixpkgs.source = nixpkgs-overlay.nixpkgs-patched."aarch64-darwin";
            nix.registry.nixpkgs.flake = nixpkgs; # pin flake so nix3 commands use system nixpkgs
            nix.nixPath = [ "nixpkgs=${nixpkgs.outPath}" ]; # pin nix path so nix2 commands use system nixpkgs

            nix.registry.config.flake = self; # make it available to use overlay packages in nix3 commands

            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              users."rishab" = ./home/rishab;
              backupFileExtension = "bak";

              extraSpecialArgs = { inherit self nixpkgs-overlay; };
            };

            nix-homebrew = {
              enable = true;
              enableRosetta = false;
              user = "rishab";
              autoMigrate = true;
              taps = {
                "homebrew/homebrew-core" = nixpkgs-overlay.taps.homebrew-core;
                "homebrew/homebrew-cask" = nixpkgs-overlay.taps.homebrew-cask;
              };
              mutableTaps = false;
            };
          }

        ];
        specialArgs = { inherit self nixpkgs-overlay; };
      };

      nixosConfigurations."Rishabs-Homelab" = nixpkgs.lib.nixosSystem {
        modules = [
          nixpkgs-overlay.nixosModules.default
          { nixpkgs.overlays = [ nixpkgs-overlay.overlays.default ]; }

          ./hosts/homelab
        ];
        specialArgs = { };
      };

      nixosConfigurations."study-usb" = nixpkgs.lib.nixosSystem {
        modules = [ ./hosts/study-usb ];
        specialArgs = { };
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

    nixpkgs-overlay = {
      url = "git+https://tangled.org/did:plc:2d23bmijyqrinjqzsss3kt4l?ref=main";
      inputs.nixpkgs.follows = "nixpkgs";
    };

  };
}
