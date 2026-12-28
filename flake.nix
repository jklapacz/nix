{
  description = "Shadowfax system configuration";

  inputs = {
    # Track the unstable channel (Hydra-tested + binary-cached) rather than
    # raw master, which forces local source builds and can be broken.
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    darwin = {
      url = "github:LnL7/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-homebrew = {
      url = "github:zhaofengli-wip/nix-homebrew";
    };
    homebrew-bundle = {
      url = "github:homebrew/homebrew-bundle";
      flake = false;
    };
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    homebrew-dbdelve = {
      url = "github:ShayanAbbas1/homebrew-dbdelve";
      flake = false;
    };
    homebrew-anthropics = {
      url = "github:anthropics/homebrew-tap";
      flake = false;
    };
    mac-app-util = {
      url = "github:hraban/mac-app-util";
    };
    nix-vscode-extensions.url = "github:nix-community/nix-vscode-extensions";
    devenv.url = "github:cachix/devenv/v2.2.1";
    opencode.url = "github:anomalyco/opencode";
    bootstrap.url = "github:jklapacz/bootstrap";
  };

  outputs =
    inputs@{
      self,
      darwin,
      nix-homebrew,
      homebrew-bundle,
      homebrew-core,
      homebrew-cask,
      homebrew-dbdelve,
      homebrew-anthropics,
      home-manager,
      nixpkgs,
      mac-app-util,
      nix-vscode-extensions,
      devenv,
      opencode,
      bootstrap,
      ...
    }:
    let
      user = "jklapacz";
      configuration =
        { pkgs, ... }:
        {
          imports = [
            ./modules/system/packages.nix
            ./modules/system/fonts.nix
            ./modules/system/homebrew.nix
          ];

          home-manager.backupFileExtension = "backup";
          system.primaryUser = "jklapacz";

          environment.etc."nix/nix.custom.conf".text = pkgs.lib.mkForce ''
            # Add nix settings to seperate conf file
            # since we use Determinate Nix on our systems.
            trusted-users = root ${user}
            extra-substituters = https://devenv.cachix.org https://nixpkgs-python.cachix.org
            extra-trusted-public-keys = nixpkgs-python.cachix.org-1:hxjI7pFxTyuTHn2NkvWCrAUcNZLNS3ZAvfYNuYifcEU= devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw=
          '';
          nixpkgs.overlays = [
            nix-vscode-extensions.overlays.default
            (final: prev: {
              devenv = devenv.packages.${final.stdenv.hostPlatform.system}.devenv;
            })
            (final: prev: {
              # Upstream's darwin node_modules hash is stale (2026-12-02, rev 03d1f51);
              # override it until they fix nix/hashes.json, then drop this.
              opencode = opencode.packages.${final.stdenv.hostPlatform.system}.opencode.overrideAttrs (old: {
                node_modules = old.node_modules.overrideAttrs {
                  outputHash = "sha256-jde0vumQVxFqXphBxE2mSjC6zfU3ANXqCCkZzOrpMEE=";
                };
              });
            })
            (final: prev: {
              bootstrap = bootstrap.packages.${final.stdenv.hostPlatform.system}.bootstrap;
            })
            (final: prev: {
              ghidra-mcp-extension = final.callPackage ./modules/ghidra-mcp/package.nix { };
              ghidra-with-mcp = final.ghidra.withExtensions (_: [ final.ghidra-mcp-extension ]);
            })
            (final: prev: {
              rea-agents = final.callPackage ./modules/rea/package.nix { };
            })
          ];
          nixpkgs.config.allowUnfree = true;

          system.configurationRevision = self.rev or self.dirtyRev or null;
          system.stateVersion = 4;

          # Replace with x86_64-darwin if on Intel Mac
          nixpkgs.hostPlatform = "aarch64-darwin";

          users.users.${user} = {
            name = user;
            home = "/Users/${user}";
          };

          programs.zsh.enable = true;

          security.sudo.extraConfig = ''
            ${user} ALL = (ALL) NOPASSWD: ALL
          '';

        };

      baseHomeConfig =
        {
          pkgs,
          lib,
          hostname,
          ...
        }:
        {
          imports = [
            ./modules/home/shell.nix
            ./modules/home/dev-tools.nix
            ./modules/home/git.nix
            ./modules/home/ssh.nix
            ./modules/home/herdr.nix
            ./modules/home/pi-extensions.nix
          ];

          home.stateVersion = "23.05";
          # Let home-manager install and manage itself.
          programs.home-manager.enable = true;
        };
      mkHomeConfig = hostname: { pkgs, lib, ... }: baseHomeConfig { inherit pkgs lib hostname; };
    in
    {
      darwinConfigurations."Shadowfax" = darwin.lib.darwinSystem {
        modules = [
          configuration
          mac-app-util.darwinModules.default
          home-manager.darwinModules.home-manager
          nix-homebrew.darwinModules.nix-homebrew
          {
            networking.hostName = "Shadowfax";
            nix = {
              enable = false;
            };
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.verbose = true;
            home-manager.users.${user} = mkHomeConfig "Shadowfax";
            home-manager.sharedModules = [
              mac-app-util.homeManagerModules.default
            ];
            nix-homebrew = {
              inherit user;
              enable = true;
              taps = {
                "homebrew/homebrew-core" = homebrew-core;
                "homebrew/homebrew-cask" = homebrew-cask;
                "homebrew/homebrew-bundle" = homebrew-bundle;
                "shayanabbas1/homebrew-dbdelve" = homebrew-dbdelve;
                "anthropics/homebrew-tap" = homebrew-anthropics;
              };
              mutableTaps = true;
              autoMigrate = false;
            };
          }
          ./hosts/darwin
        ];
      };

      darwinConfigurations."Anduril" = darwin.lib.darwinSystem {
        modules = [
          configuration
          mac-app-util.darwinModules.default
          home-manager.darwinModules.home-manager
          nix-homebrew.darwinModules.nix-homebrew
          {
            networking.hostName = "Anduril";
            nix = {
              enable = false;
            };
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.verbose = true;
            home-manager.users.${user} = mkHomeConfig "Anduril";
            home-manager.sharedModules = [
              mac-app-util.homeManagerModules.default
            ];
            nix-homebrew = {
              inherit user;
              enable = true;
              taps = {
                "homebrew/homebrew-core" = homebrew-core;
                "homebrew/homebrew-cask" = homebrew-cask;
                "homebrew/homebrew-bundle" = homebrew-bundle;
                "shayanabbas1/homebrew-dbdelve" = homebrew-dbdelve;
                "anthropics/homebrew-tap" = homebrew-anthropics;
              };
              mutableTaps = true;
              autoMigrate = false;
            };
          }
          ./hosts/darwin
        ];
      };

      darwinConfigurations."Gimli" = darwin.lib.darwinSystem {
        modules = [
          configuration
          mac-app-util.darwinModules.default
          home-manager.darwinModules.home-manager
          nix-homebrew.darwinModules.nix-homebrew
          {
            networking.hostName = "Gimli";
            nix = {
              enable = false;
            };
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.verbose = true;
            home-manager.users.${user} = mkHomeConfig "Gimli";
            home-manager.sharedModules = [
              mac-app-util.homeManagerModules.default
            ];
            nix-homebrew = {
              inherit user;
              enable = true;
              taps = {
                "homebrew/homebrew-core" = homebrew-core;
                "homebrew/homebrew-cask" = homebrew-cask;
                "homebrew/homebrew-bundle" = homebrew-bundle;
                "shayanabbas1/homebrew-dbdelve" = homebrew-dbdelve;
                "anthropics/homebrew-tap" = homebrew-anthropics;
              };
              mutableTaps = true;
              autoMigrate = false;
            };
          }
          ./hosts/darwin
        ];
      };
    };
}
