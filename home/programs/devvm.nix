{ pkgs, ... }:
# `devvm [herdr args...]`: attach to herdr on dev-vm over mosh (for travel /
# flaky networks) while still giving herdr panes this machine's SSH agent.
#
# mosh cannot forward an agent, so a background `ssh -A` registers the
# forwarded socket with the herdr server (`server.ssh_agent.register`, the
# same call `herdr --remote` makes). The registration lasts while that API
# connection stays open; the loop reconnects after network changes.
#
# Remote side notes (dev-vm uses Tailscale SSH):
# - a dropped session leaves its process running, but Tailscale removes the
#   forwarded agent socket, so the holder exits once the socket is gone;
# - a reconnect from the same client kills its previous holder first, so a
#   half-dead registration cannot shadow the new one (herdr uses the first
#   registered agent that accepts a connection).
#
# DEVVM_HOST overrides the target (default: dev-vm). Log: ~/.local/state/devvm.log
let
  devvm = pkgs.writeShellApplication {
    name = "devvm";
    text = ''
      host=''${DEVVM_HOST:-dev-vm}
      client=$(hostname -s)
      client=''${client//[^A-Za-z0-9_-]/}
      log=''${XDG_STATE_HOME:-$HOME/.local/state}/devvm.log
      mkdir -p "$(dirname "$log")"
      : >"$log"

      # Runs in the remote login shell (zsh). @CLIENT@ is substituted below.
      read -r -d "" remote <<'EOF' || true
      zmodload zsh/net/socket zsh/zselect || exit 1
      [[ -S $SSH_AUTH_SOCK ]] || { print -u2 "devvm: no forwarded agent"; exit 1; }
      pidfile=$HOME/.cache/devvm-agent-@CLIENT@.pid
      mkdir -p $HOME/.cache
      if [[ -r $pidfile ]]; then
        old=$(<$pidfile)
        [[ -r /proc/$old/cmdline && "$(</proc/$old/cmdline)" == *devvm-agent* ]] && kill $old 2>/dev/null
      fi
      print $$ >| $pidfile
      zsocket $HOME/.config/herdr/herdr.sock || exit 1
      fd=$REPLY
      print -u $fd '{"id":"devvm-agent","method":"server.ssh_agent.register","params":{"socket_path":"'$SSH_AUTH_SOCK'"}}'
      read -t 5 -u $fd reply || { print -u2 "devvm: no reply from herdr"; exit 1; }
      [[ $reply == *'"error"'* ]] && { print -u2 "devvm: herdr rejected agent: $reply"; exit 1; }
      print -u2 "devvm: registered $SSH_AUTH_SOCK"
      # Hold the registration while the forwarded socket exists and herdr keeps
      # the connection open (it closes it e.g. on live handoff -> re-register).
      while [[ -S $SSH_AUTH_SOCK ]]; do
        zselect -t 200 -r $fd && break
      done
      EOF
      remote=''${remote//@CLIENT@/$client}

      # Stops with devvm: via the EXIT trap below, or by noticing devvm is gone
      # (e.g. kill -9), so it can never outlive the mosh session.
      parent=$$
      hold_agent() {
        local ssh_pid=""
        trap 'kill "$ssh_pid" 2>/dev/null; exit 0' TERM HUP INT
        while kill -0 "$parent" 2>/dev/null; do
          ssh -A -T -o BatchMode=yes -o ServerAliveInterval=5 -o ServerAliveCountMax=3 \
            "$host" "$remote" </dev/null >/dev/null 2>>"$log" &
          ssh_pid=$!
          while kill -0 "$parent" 2>/dev/null && kill -0 "$ssh_pid" 2>/dev/null; do
            sleep 1
          done
          kill "$ssh_pid" 2>/dev/null || true
          wait "$ssh_pid" 2>/dev/null || true
          kill -0 "$parent" 2>/dev/null || break
          echo "devvm: agent holder exited, reconnecting in 3s" >>"$log"
          sleep 3
        done
      }

      hold_agent &
      holder=$!
      trap 'kill "$holder" 2>/dev/null' EXIT

      mosh "$host" -- herdr "$@"
    '';
  };
in
{
  home.packages = [ devvm ];
}
