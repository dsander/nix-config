{ lib, pkgs, ... }:

{
  # Upstream does not publish a package for the Intel Mac (osprey).
  config = lib.mkIf (builtins.elem pkgs.stdenv.hostPlatform.system [
    "aarch64-darwin"
    "aarch64-linux"
    "x86_64-linux"
  ]) {
    programs.hermes-agent.enable = true;

    # Manage configuration without installing an always-on messaging or web
    # service. The interactive CLI starts its local gateway when needed.
    services.hermes-agent = {
      enable = true;
      gateway.enable = false;
      backend.mode = "none";

      settings = {
        model = {
          provider = "openai-codex";
          default = "gpt-6-sol";
        };
        # Give Hermes its own OAuth login; sharing rotating refresh tokens
        # with Codex CLI can invalidate one application's login.
        auth.adopt_external_logins = false;
        display.interface = "tui";
        terminal = {
          backend = "local";
          cwd = ".";
        };
        # Updates are owned by the release pin in flake.nix.
        updates.check = false;
      };
    };
  };
}
