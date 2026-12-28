{ config, pkgs, lib, unstablePkgs, ... }:
{
  home.packages = with pkgs; [
    lua
  ];

  home.activation.createZinitCompletionsDir = ''
    $DRY_RUN_CMD mkdir -p $HOME/.cache/zinit/completions
  '';

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    enableCompletion = true;
    defaultKeymap = "emacs";
    # Non-interactive ssh commands (e.g. mosh starting mosh-server) only read
    # .zshenv, so put the Nix profile on PATH there on non-NixOS Linux hosts.
    envExtra = lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
      if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
        . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
      fi
      # Nix's ncurses only searches the Nix store, so a Nix-built zsh does not
      # know terminal types installed by distro packages (e.g. Rex's xterm-rex
      # in /usr/share/terminfo) and garbles line editing. The leading empty
      # entry keeps ncurses' own directory; re-setting TERM reloads the entry.
      export TERMINFO_DIRS="''${TERMINFO_DIRS:-}:/etc/terminfo:/lib/terminfo:/usr/share/terminfo"
      export TERM="$TERM"
    '';
    # zprof.enable = true;
    history = {
      extended = true;
      save = 100000000;
      size = 100000000;
      share = true;
      expireDuplicatesFirst = true;
      ignoreDups = true;
      ignoreSpace = true;
    };
    localVariables = {
      POWERLEVEL9K_LEFT_PROMPT_ELEMENTS = [
        "context" # user@hostname
        "dir" # current directory
        "vcs" # git status
        "terraform" # terraform workspace
      ];
      POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS = [ ];
      POWERLEVEL9K_MODE = "nerdfont-complete";
      POWERLEVEL9K_VCS_DISABLE_GITSTATUS_FORMATTING = false;
      POWERLEVEL9K_VCS_GIT_ICON = "";
      POWERLEVEL9K_HOME_ICON = "";
      POWERLEVEL9K_HOME_SUB_ICON = "";
      POWERLEVEL9K_ETC_ICON = "";
    };
    shellAliases = {
      diffscreens = "cd ~/Dropbox/Screenshots && compare - density 300 \"`ls -tr | tail -2|head -1`\" \"`ls -tr | tail -1`\" - compose src diff.png; open diff.png";
      mux = "tmuxinator";
      nhssh = "ssh -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no";
      nhscp = "scp -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no";
      cleanup = "find . -name '*.DS_Store' -type f -ls -delete";
      vim = "nvim";
      dokku = "bash ~/code/infrastructure/dokku/contrib/dokku_client.sh";
      lg = "lazygit";
      jjr = "jj log --no-pager --reversed";
      tllm = "term-llm";
    };

    initContent =
      let
        zshConfigEarlyInit = lib.mkOrder 500 ''
          # Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
          # Initialization code that may require console input (password prompts, [y/n]
          # confirmations, etc.) must go above this block, everything else may go below.
          if [[ -r "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh" ]]; then
            source "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh"
          fi
        '';
        zshConfig = lib.mkOrder 1000 (''
          setopt incappendhistory
          setopt promptsubst

          # handy keybindings
          bindkey "^e" end-of-line
          bindkey "^f" end-of-line
          bindkey "^b" beginning-of-line
          bindkey "^k" kill-line
          bindkey "^d" delete-char
          bindkey "^p" history-search-backward
          bindkey "^n" history-search-forward
          bindkey "^y" accept-and-hold
          bindkey "^w" backward-kill-word
          bindkey "^u" backward-kill-line
          bindkey "\e[3~" delete-char

          # Use vim keys in tab complete menu:
          zmodload -i zsh/complist
          bindkey -M menuselect 'h' vi-backward-char
          bindkey -M menuselect 'k' vi-up-line-or-history
          bindkey -M menuselect 'l' vi-forward-char
          bindkey -M menuselect 'j' vi-down-line-or-history

          # Open current command in Vim
          autoload -z edit-command-line
          zle -N edit-command-line
          bindkey "^x^e" edit-command-line

          # makes color constants available
          autoload -U colors
          colors
        '' + (builtins.readFile ./config/zshrc));
        systemSpecific =
          lib.mkOrder 1001 (if pkgs.stdenv.hostPlatform.isDarwin then
            ''
              eval "$(/opt/homebrew/bin/brew shellenv)"
              # This seems to be necessary now to install psych (we also need libyaml)
              export CPATH=$(brew --prefix)/include
              export LIBRARY_PATH=$(brew --prefix)/lib

              # enable colored output from ls, etc. on FreeBSD-based systems
              export CLICOLOR=1

              zstyle ":completion:*" list-colors “''${(s.:.)LS_COLORS}”

              zinit ice wait pick'init.zsh' compile'*.zsh' lucid
              zinit load laggardkernel/zsh-iterm2

              # Set locale to UTF-8
              export LC_ALL=en_US.UTF-8
              export LANG=en_US.UTF-8
            ''
          else
            ''
              zinit ice atclone"dircolors -b LS_COLORS > clrs.zsh" \
                  atpull'%atclone' pick"clrs.zsh" nocompile'!' \
                  atload'zstyle ":completion:*" list-colors “''${(s.:.)LS_COLORS}”'
              zinit load trapd00r/LS_COLORS
            '');

      in
      lib.mkMerge [ zshConfigEarlyInit zshConfig systemSpecific ];

    plugins = [
      {
        name = "zinit";
        src = unstablePkgs.zinit;
        file = "share/zinit/zinit.zsh";
      }
      {
        name = "powerlevel10k";
        src = unstablePkgs.zsh-powerlevel10k;
        file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
      }
      {
        name = "zsh-fast-syntax-highlighting";
        src = pkgs.zsh-fast-syntax-highlighting;
        file = "share/zsh/site-functions/fast-syntax-highlighting.plugin.zsh";
      }
      {
        name = "bundler";
        src = pkgs.oh-my-zsh;
        file = "share/oh-my-zsh/plugins/bundler/bundler.plugin.zsh";
      }
    ];
  };
}
