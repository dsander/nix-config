{ config, stablePkgs, lib, ... }:
# Rex (Ghostty-based multiplexer), set up to look and behave like our Ghostty.
#
# programs.rex comes from Rex's flake (rex.homeManagerModules.default). It
# installs the rex CLI, the xterm-rex terminfo entry in ~/.terminfo, and an ssh
# guard in ~/.ssh/config that makes ssh from a Rex terminal announce
# xterm-256color, so hosts without the entry keep working. It is on for the
# Mac here; hosts that run a server set services.rex.enable, which turns it on.
#
# init.lua is read by the server, so it goes to every machine with Rex: the Mac
# app attached to dev-vm uses dev-vm's bindings. It only handles key bindings
# so far; everything else is a GUI setting stored in the com.superlogical.rex
# defaults domain, so it is written there. The values were taken from what the
# Settings window stores. Rex reads them at launch, so restart Rex after a
# switch that changes them. Font size is not set: Rex stores nothing at its
# default.
let
  # Rex has no Intel Mac build.
  isRexMac = stablePkgs.stdenv.hostPlatform.system == "aarch64-darwin";

  # Colours come from the shared Ghostty config, so both stay in step.
  ghostty = lib.listToAttrs (map
    (line:
      let m = builtins.match "([a-z-]+) *= *(.*)" line;
      in lib.nameValuePair (builtins.elemAt m 0) (builtins.elemAt m 1))
    (lib.filter (l: builtins.match "[a-z-]+ *=.*" l != null && !lib.hasPrefix "palette" l)
      (lib.splitString "\n" (builtins.readFile ../config/ghostty/config))));
  ansiHex = lib.listToAttrs (lib.concatMap
    (line:
      let m = builtins.match "palette *= *([0-9]+)=(#[0-9A-Fa-f]{6})" line;
      in lib.optional (m != null) (lib.nameValuePair (builtins.elemAt m 0) (builtins.elemAt m 1)))
    (lib.splitString "\n" (builtins.readFile ../config/ghostty/config)));

  rgb = r: g: b: { alpha = 1; red = r / 255.0; green = g / 255.0; blue = b / 255.0; colorSpace = "srgb"; };
  hex = h:
    let byte = i: lib.fromHexString (builtins.substring i 2 (lib.removePrefix "#" h));
    in rgb (byte 0) (byte 2) (byte 4);

  # xterm's colours 16-255 (6x6x6 cube, then a grey ramp), which Rex keeps
  # alongside the 16 theme colours.
  cubeLevel = n: if n == 0 then 0 else 55 + 40 * n;
  paletteBase = lib.listToAttrs (map
    (i:
      lib.nameValuePair (toString i) (
        if i < 232 then
          let c = i - 16; in rgb (cubeLevel (c / 36)) (cubeLevel (lib.mod (c / 6) 6)) (cubeLevel (lib.mod c 6))
        else
          let v = 8 + 10 * (i - 232); in rgb v v v
      ))
    (lib.range 16 255));

  themeID = "custom-720D983C-7EC3-4DAC-A9A9-975D7855308D";
  # Same shape as a theme imported in Settings > Themes > Import Theme.
  # This replaces every custom theme: add new ones here, not in the GUI.
  customThemes = builtins.toFile "rex-custom-themes.json" (builtins.toJSON [{
    id = themeID;
    name = "Dracula VanHelsing";
    appearance = "dark";
    createdAt = 818035097.318309;
    source.ghosttyFile.fileName = "Dracula VanHelsing";
    palette = {
      ansi = map (i: hex ansiHex.${toString i}) (lib.range 0 15);
      background = hex ghostty.background;
      foreground = hex ghostty.foreground;
      cursor = hex ghostty.cursor-color;
      cursorText = hex ghostty.cursor-text;
      selectionBackground = hex ghostty.selection-background;
      selectionForeground = hex ghostty.selection-foreground;
      inherit paletteBase;
      paletteOverrides = { };
      paletteGenerate = false;
      paletteHarmonious = false;
    };
  }]);
in
lib.mkMerge [
{
  # Written only where programs.rex is enabled.
  programs.rex.config = ''
    -- Same tab switching as Ghostty. Rex's defaults send these keys to the
    -- terminal (pane.send_key), like iTerm's line start/end.
    rex.bind("cmd+left", "client.tab.previous")
    rex.bind("cmd+right", "client.tab.next")
  '';

  # The server does not watch init.lua; make a running one read it again.
  home.activation.rexConfigReload = lib.mkIf config.programs.rex.enable
    (lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${lib.getExe config.programs.rex.package} config reload --autostart=false >/dev/null 2>&1 || true
    '');
}
(lib.mkIf isRexMac {
  # The Rex app runs the server on macOS; this adds the CLI, terminfo and guard.
  programs.rex.enable = true;

  targets.darwin.defaults."com.superlogical.rex" = {
    "Workspace.appearance" = "dark";
    "Workspace.darkThemeID" = themeID;
    "Workspace.terminalFontName" = "Hack Nerd Font Mono";
    "Workspace.terminalAllowsLigatures" = false;
    "Workspace.terminalCursorStyle" = "block";
    # Ignore programs asking for another cursor, like Ghostty's no-cursor
    # shell integration.
    "Workspace.terminalCursorStyleForced" = true;
    "Workspace.terminalOptionKeyBehavior" = "actsAsAlt";
  };

  # Rex stores themes as JSON in a data value, which targets.darwin.defaults
  # cannot write.
  home.activation.rexThemes = lib.hm.dag.entryAfter [ "setDarwinDefaults" ] ''
    run /usr/bin/defaults write com.superlogical.rex Workspace.customThemes \
      -data "$(/usr/bin/xxd -p ${customThemes} | /usr/bin/tr -d '\n')"
  '';
})
]
