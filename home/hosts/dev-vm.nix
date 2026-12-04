{ ... }:

{
  # Rex server as a systemd user service (see ../programs/rex.nix). Needs
  # `loginctl enable-linger` once, or it stops with the last ssh session and
  # takes every Rex session with it.
  services.rex.enable = true;
}
