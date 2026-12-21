{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    nixpkgs-darwin.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";

    vscode-server.url = "github:nix-community/nixos-vscode-server";

    atuin.url = "github:atuinsh/atuin/v18.26.0";

    herdr = {
      url = "github:dsander/herdr/add-last-tab-command";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    tuicr = {
      url = "github:agavra/tuicr/v0.30.0";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    mise = {
      url = "github:jdx/mise/v2026.12.3";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # Prebuilt Rex release (CLI, server, terminfo) and its home-manager module.
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    hermes-agent = {
      url = "github:NousResearch/hermes-agent/v0.23.6";
      # Keep the release's tested nixpkgs/Python dependency set.
      inputs.home-manager.follows = "home-manager";
    };

    dracula-tuicr = {
      url = "github:dracula/tuicr/1b6ce673e64701a55c5f885b8bae5b7d24ef7571";
      flake = false;
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:LnL7/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ self
    , nixpkgs
    , nixpkgs-unstable
    , nixpkgs-darwin
    , home-manager
    , nix-darwin
    , vscode-server
    , atuin
    , herdr
    , tuicr
    , mise
    , hermes-agent
    , rex
    , dracula-tuicr
    , ...
    }:
    let
      inherit (inputs.nixpkgs) lib;
      overlays = [
        atuin.overlays.default
        (final: prev: {
          rbw = prev.rbw.override { };
        })
        herdr.overlays.default
        (final: prev: {
          tuicr = tuicr.packages.${prev.stdenv.hostPlatform.system}.default;
          # Claude Code skill + pane wrappers (tmux, zellij, herdr, cmux).
          tuicr-skill = "${tuicr}/skills/tuicr";
          tuicr-dracula-themes = "${dracula-tuicr}/themes";
        })
        (final: prev: {
          mise = mise.packages.${prev.stdenv.hostPlatform.system}.default.overrideAttrs { doCheck = false; };
        })
      ];

      inputs = { inherit nix-darwin home-manager nixpkgs nixpkgs-unstable; };
      # creates correct package sets for specified arch
      genPkgs = system: import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = overlays;
      };
      genUnstablePkgs = system: import nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
        overlays = overlays;
      };
      genDarwinPkgs = system: import nixpkgs-darwin {
        inherit system;
        config.allowUnfree = true;
        overlays = overlays;
      };

      customModules = [
        ./modules/services/syncthing.nix
      ];

      hostSpecs = {
        osprey = {
          kind = "darwin";
          system = "x86_64-darwin";
          username = "dominik";
        };
        thorax = {
          kind = "darwin";
          system = "aarch64-darwin";
          username = "dominik";
        };
        testnix = {
          kind = "nixos";
          system = "x86_64-linux";
          username = "dominik";
        };
        lima-ubuntu-lts = {
          kind = "linux-home";
          system = "x86_64-linux";
          username = "dominik";
          homeDirectory = "/home/dominik.linux";
        };
        workstation = {
          kind = "linux-home";
          platform = "wsl";
          system = "x86_64-linux";
          username = "dominik";
        };
        dev-vm = {
          kind = "linux-home";
          system = "x86_64-linux";
          username = "dominik";
        };
        cachyos-x8664 = {
          kind = "linux-home";
          system = "x86_64-linux";
          username = "dominik";
          desktop = true;
          systemOnePasswordCli = true;
          systemZsh = true;
        };
        megathron = {
          kind = "linux-home";
          system = "x86_64-linux";
          username = "dominik";
          desktop = true;
          systemOnePasswordCli = true;
          systemZsh = true;
        };
      };

      selectHostSpecs = kind: lib.filterAttrs (_: spec: spec.kind == kind) hostSpecs;

      hostImports = {
        cli = [
          hermes-agent.homeManagerModules.default
          rex.homeManagerModules.default
          ./home/programs/hermes.nix
          ./home/profiles/cli.nix
        ];
        guiBase = [ ./home/profiles/gui-base.nix ];
      };

      homeImportsFor = { desktop ? false, platform ? "linux", hostName ? null }:
        hostImports.cli
        ++ lib.optionals desktop hostImports.guiBase
        ++ lib.optionals (hostName == "megathron") [ ./home/hosts/megathron.nix ]
        ++ lib.optionals (hostName == "dev-vm") [ ./home/hosts/dev-vm.nix ]
        ++ lib.optionals (platform == "wsl") [ ./home/platforms/wsl.nix ]
        ++ customModules;

      mkPkgsFor = { kind, system }:
        let
          stablePkgs = if kind == "darwin" then genDarwinPkgs system else genPkgs system;
        in
        {
          inherit stablePkgs;
          unstablePkgs = genUnstablePkgs system;
        };

      mkHomeManagerModule =
        { username
        , stablePkgs
        , unstablePkgs
        , homeImports ? hostImports.cli ++ customModules
        }:
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.users.${username} = { imports = homeImports; };
          home-manager.extraSpecialArgs = { inherit unstablePkgs stablePkgs; };
        };

      mkManagedSystem = { kind, system, hostName, username }:
        let
          inherit (mkPkgsFor { inherit kind system; }) stablePkgs unstablePkgs;
          systemBuilder = if kind == "darwin" then nix-darwin.lib.darwinSystem else nixpkgs.lib.nixosSystem;
          homeManagerModule =
            if kind == "darwin" then home-manager.darwinModules.home-manager else home-manager.nixosModules.home-manager;
          hostModule = if kind == "darwin" then ./hosts/darwin/${hostName} else ./hosts/nixos/${hostName};
          commonModule =
            if kind == "darwin" then ./hosts/common/darwin-common.nix else ./hosts/common/nixos-common.nix;
        in
        systemBuilder (
          {
            inherit system;
            modules = [
              { _module.args = { inherit unstablePkgs stablePkgs; }; }
              ./hosts/common/base.nix
              hostModule
            ]
            ++ lib.optionals (kind == "nixos") [ vscode-server.nixosModules.default ]
            ++ [
              homeManagerModule
              ({ networking.hostName = hostName; } // mkHomeManagerModule {
                inherit username stablePkgs unstablePkgs;
              })
              commonModule
            ];
          }
          // lib.optionalAttrs (kind == "darwin") { inherit inputs; }
        );

      mkLinuxHome =
        { kind
        , system
        , hostName
        , username
        , homeDirectory ? "/home/${username}"
        , desktop ? false
        , platform ? "linux"
        , systemOnePasswordCli ? false
          # Use the distro zsh as login shell so logins survive /nix and the
          # profile in $HOME getting out of sync (e.g. after a snapper rollback).
        , systemZsh ? false
        }:
        let
          inherit (mkPkgsFor { inherit kind system; }) stablePkgs unstablePkgs;
        in
        home-manager.lib.homeManagerConfiguration
          {
            pkgs = stablePkgs;
            modules = [
              { _module.args = { inherit unstablePkgs stablePkgs; }; }
            ]
            ++ homeImportsFor { inherit desktop platform hostName; }
            ++ [
              ({ config, lib, pkgs, ... }:
                let
                  packageGroups = import ./packages { inherit stablePkgs unstablePkgs lib; };
                in
                {
                  home = {
                    username = username;
                    homeDirectory = homeDirectory;
                    packages =
                      let
                        # Provided by the distro instead. Nix's ffmpeg looks for the GPU
                        # driver only in /run/opengl-driver/lib, so CUDA/NVENC fail on
                        # non-NixOS desktops; the distro build finds the host driver.
                        excluded =
                          lib.optional systemOnePasswordCli unstablePkgs._1password-cli
                          ++ lib.optional desktop stablePkgs.ffmpeg;
                      in
                      lib.subtractLists excluded packageGroups.development;
                  };

                  home.activation.make-zsh-default-shell = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
                    PATH="/usr/bin:/bin:$PATH"
                    ZSH_PATH="${if systemZsh then "/usr/bin/zsh" else "/home/${username}/.nix-profile/bin/zsh"}"
                    if [[ $(getent passwd ${username}) != *"$ZSH_PATH" ]]; then
                      echo "Setting zsh as default shell (using chsh). Password might be necessary."
                      if ! grep -q $ZSH_PATH /etc/shells; then
                        echo "Adding zsh to /etc/shells"
                        $DRY_RUN_CMD echo "$ZSH_PATH" | sudo tee -a /etc/shells
                      fi
                      echo "Running chsh to make zsh the default shell"
                      $DRY_RUN_CMD chsh -s $ZSH_PATH ${username}
                      echo "zsh is now set as default shell !"
                    fi
                  '';
                })
            ];
          };
    in
    {
      darwinConfigurations = lib.mapAttrs
        (
          hostName: spec: mkManagedSystem ({ inherit hostName; } // spec)
        )
        (selectHostSpecs "darwin");

      nixosConfigurations = lib.mapAttrs
        (
          hostName: spec: mkManagedSystem ({ inherit hostName; } // spec)
        )
        (selectHostSpecs "nixos");

      homeManagerConfigurations = lib.mapAttrs
        (
          hostName: spec: mkLinuxHome ({ inherit hostName; } // spec)
        )
        (selectHostSpecs "linux-home");
    };
}
