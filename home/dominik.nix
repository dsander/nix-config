{ unstablePkgs, stablePkgs, modulesPath, lib, config, ... }:
let
  # pi packages (extensions, skills, prompts, themes) installed into
  # ~/.pi/agent/settings.json by the install-pi-coding-agent activation script.
  piPackages = [
    "npm:@gotgenes/pi-anthropic-auth"
  ];
in
{
  imports = [
    ./platforms/darwin.nix
    ./programs/zsh.nix
    ./programs/claude.nix
    ./programs/clip.nix
    ./programs/devvm.nix
    ./programs/rex.nix
    ./programs/tuicr.nix
  ];
  home.stateVersion = "25.11";
  disabledModules = [ "${modulesPath}/services/syncthing.nix" ];

  # list of programs
  # https://mipmip.github.io/home-manager-option-search

  home.sessionVariables = {
    EDITOR = "nvim";
    # This breaks vim in non tmux terminal on WSL
    # TERM = "screen-256color";
    DEFAULT_USER = "dominik";
    BUNDLER_EDITOR = "nvim";
    GIT_EDITOR = "nvim";
    COMPOSE_MENU = "0";
  };
  home.sessionPath = [
    "$HOME/.cargo/bin"
    "$HOME/bin"
    "$HOME/.npm/packages/bin"
    "$HOME/.local/bin"
  ];

  programs.direnv = {
    enable = true;
    package = stablePkgs.direnv.overrideAttrs (_: {
      # TODO: remove once https://github.com/NixOS/nixpkgs/issues/507531 is fixed.
      doCheck = false;
    });
    nix-direnv.enable = true;
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = false; # If we enable this, remove the junegunn/fzf plugins
    tmux.enableShellIntegration = true;
    package = unstablePkgs.fzf;
  };

  programs.gh = {
    enable = true;
  };

  programs.ripgrep = {
    enable = true;
    package = unstablePkgs.ripgrep;
    arguments = [
      "--max-columns=5000"
      "--max-columns-preview"
      "--type-add"
      "ruby:*.{haml,feature,scss,coffee}*"
      "--smart-case"
      "--glob=!vendor"
      "--glob=!log"
      "--glob=!tmp"
      "--glob=!doc"
      "--glob=!coverage"
      "--glob=!.cargo"
      "--glob=!.git"
      "--hidden"
    ];
  };

  programs.delta = {
    enable = true;
    options = {
      max-line-length = 2048;
      syntax-theme = "Dracula";
      plus-style = "syntax #003800";
      minus-style = "syntax #3f0001";
      navigate = true;
    };
    enableGitIntegration = true;
  };

  programs.git = {
    enable = true;
    lfs.enable = true;
    settings = {
      user = {
        email = "git@dsander.de";
        name = "Dominik Sander";
      };
      push.default = "simple";
      fetch.prune = true;
      merge.ff = "only";
      # color.ui = true; # We probably want the default of auto
      init.defaultBranch = "main";
      merge.conflictstyle = "zdiff3";
      rebase.autosquash = true;
      commit.verbose = true;
      rerere.enabled = true;
      diff.algorithm = "histogram";
      # transfer.fsckobjects = true;
      # fetch.fsckobjects = true;
      # receive.fsckObjects = true;
      status.submoduleSummary = true;
      submodule."spec/samples".ignore = "dirty";
      diff.submodule = "log";
      diff.ansible-vault = {
        textconv = "f() { ansible-vault view \"$1\" 2>/dev/null || cat \"$1\"; }; f";
        cachetextconv = false;
      };
      diff.sopsdiffer = {
        textconv = "sops decrypt";
        cachetextconv = false;
      };
      rebase.updateRefs = true;
      url = {
        "ssh://git@github.com/" = {
          pushInsteadOf = "https://github.com/";
        };
        "ssh://git@gitlab.com/" = {
          pushInsteadOf = "https://gitlab.com/";
        };
        "ssh://git@gitlab.office.flavoursys.com/" = {
          insteadOf = "https://gitlab.office.flavoursys.com/";
        };
      };
      alias = {
        co = "checkout";
        ec = "config --global -e";
        up = "!git pull --rebase --prune $@ && git submodule update --init --recursive";
        cob = "checkout -b";
        cm = "!git add -A && git commit -m";
        save = "!git add -A && git commit -m 'SAVEPOINT'";
        wip = "!git add -u && git commit -m 'WIP'";
        undo = "reset HEAD~1 --mixed";
        amend = "commit -a --amend";
        wipe = "!git add -A && git commit -qm 'WIPE SAVEPOINT' && git reset HEAD~1 --hard";
        bclean = "!f() { git branch --merged \${1-master} | grep -v \" \${1-master}$\" | xargs -r git branch -d; }; f";
        bdone = "!f() { git checkout \${1-master} && git up && git bclean \${1-master}; }; f";
        wdiff = "diff --color-words";
        lola = "log --graph --decorate --pretty=oneline --abbrev-commit --all";
        dc = "diff --cached";
        pushb = "!git push --set-upstream origin `git rev-parse --abbrev-ref HEAD`";
        branch-history = "for-each-ref --sort=committerdate refs/heads/ --format='%(color: yellow)%(committerdate:short) %(color: cyan)%(refname:short)  %(color: reset)%(subject)'";
        du = "!git diff @{u}";
      };
    };
    ignores = [
      ".DS_Store"
      "*.sw[nop]"
      ".bundle"
      ".byebug_history"
      ".env"
      "db/*.sqlite3"
      "log/*.log"
      "rerun.txt"
      "tags"
      "!tags/"
      "tmp/**/*"
      "!tmp/cache/.keep"
      "*.pyc"
      ".project-notes"
      ".gitignore.local"
    ];
  };

  programs.jujutsu = {
    enable = true;
    package = unstablePkgs.jujutsu;
  };


  programs.neovim = {
    enable = true;
    viAlias = true;
    vimAlias = true;
    vimdiffAlias = true;

    # nvim plugin providers
    withNodeJs = true;
    withRuby = true;
    withPython3 = true;
    extraConfig = ''
      set runtimepath+=~/.vim,~/.vim/after
      set packpath+=~/.vim
      source ~/.vimrc
    '';
  };

  programs.tmux = {
    enable = true;
    # $TERM INSIDE tmux (also what ssh sends to remote hosts).
    terminal = "tmux-256color";
    extraConfig = (builtins.readFile ./config/tmux.conf);
    # See https://www.github.com/nix-community/home-manager/issues/6266
    sensibleOnTop = false;
  };

  programs.atuin = {
    enable = true;
    package = unstablePkgs.atuin;
    settings = {
      # This should be more efficient, lets try to learn it
      enter_accept = true;
      filter_mode_shell_up_key_binding = "session";
      search_mode = "daemon-fuzzy";
      threads.capture = true;
      daemon = {
        enabled = true;
        autostart = true;
      };
      sync = {
        records = true;
      };
    };
  };

  home.file = {
    # hammerspoon = lib.mkIf stablePkgs.stdenv.hostPlatform.isDarwin {
    #   source = ./hammerspoon;
    #   target = ".hammerspoon";
    #   recursive = true;
    # };
    vim = {
      source = ./config/vim;
      target = ".vim";
      recursive = true;
    };
    vimrc = {
      source = ./config/vimrc;
      target = ".vimrc";
    };
    pgclirc = {
      source = ./config/pgclirc;
      target = ".pgclirc";
    };
    jjconfig = {
      source = ./config/jj/config.toml;
      target = ".config/jj/config.toml";
    };
    npmrc = {
      text = ''
        prefix = ${config.home.homeDirectory}/.npm/packages
      '';
      target = ".npmrc";
    };
    herdrConfig = {
      source = ./config/herdr/config.toml;
      target = ".config/herdr/config.toml";
    };
  };

  programs.lazygit = {
    enable = true;
    package = unstablePkgs.lazygit;
    settings = {
      git = {
        diffRenderers = [
          {
            colorArg = "always";
            command = "delta --paging=never --line-numbers --hyperlinks --hyperlinks-file-link-format=\"vscode://file/{path}:{line}\"";
          }
        ];
      };
      gui = {
        nerdFontsVersion = "2";
      };
    };
  };

  services.syncthing = {
    enable = true;
    tray.enable = true;
    package = unstablePkgs.syncthing;
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "*" = {
        ServerAliveInterval = 10;
        ServerAliveCountMax = 3;
        ForwardAgent = false;
        AddKeysToAgent = "yes";
      };
      "dev-vm" = {
        HostName = "dev-vm.discus-pirate.ts.net";
        User = "dominik";
        ForwardAgent = true;
      };
      "dev-vm.lan dev-vm.discus-pirate.ts.net 100.74.244.111" = {
        User = "dominik";
        ForwardAgent = true;
      };
      "megathron megathron.lan megathron.discus-pirate.ts.net" = {
        User = "dominik";
        ForwardAgent = true;
      };
      "amarr" = {
        HostName = "amarr.lan";
        User = "dominik";
        ForwardAgent = true;
      };
    };
  };

  programs.helix = {
    enable = true;
    package = unstablePkgs.helix;
    settings = {
      theme = "dracula_at_night";
    };
    languages = {
      language-server.codebook = {
        command = "${unstablePkgs.codebook}/bin/codebook-lsp";
        args = [ "serve" ];
      };

      language = [{
        name = "git-commit";
        language-servers = [ "codebook" ];
      }];
    };
  };

  programs.mise = {
    enable = true;
    package = unstablePkgs.mise;
  };

  programs.home-manager.enable = true;

  programs.zoxide = {
    enable = true;
  };

  home.activation.install-gemini = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    export PATH=${stablePkgs.nodejs}/bin:$PATH
    if ! ${stablePkgs.nodejs}/bin/npm list -g @google/gemini-cli >/dev/null 2>&1; then
      echo "Installing @google/gemini-cli globally using npm"
      ${stablePkgs.nodejs}/bin/npm install -g @google/gemini-cli
    fi
  '';

  home.activation.install-pi-coding-agent = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    export PATH=${stablePkgs.nodejs}/bin:$PATH
    export PI_SKIP_VERSION_CHECK=1
    if ! ${stablePkgs.nodejs}/bin/npm list -g @earendil-works/pi-coding-agent >/dev/null 2>&1; then
      echo "Installing @earendil-works/pi-coding-agent globally using npm"
      ${stablePkgs.nodejs}/bin/npm install -g --ignore-scripts @earendil-works/pi-coding-agent
    fi

    # pi keeps its own mutable state in ~/.pi/agent/settings.json (theme, default
    # model, ...), so packages are installed through the CLI instead of managing
    # that file declaratively.
    pi=${config.home.homeDirectory}/.npm/packages/bin/pi
    if [ -x "$pi" ]; then
      installed=$("$pi" list 2>/dev/null || true)
      for piPackage in ${lib.escapeShellArgs piPackages}; do
        if ! printf '%s' "$installed" | grep -qF "$piPackage"; then
          echo "Installing pi package $piPackage"
          "$pi" install "$piPackage"
        fi
      done
    fi
  '';
}
