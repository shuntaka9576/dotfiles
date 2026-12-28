{
  config,
  lib,
  pkgs,
  ...
}:
let
  macState = "${config.home.homeDirectory}/Library/Application Support/rex";
  xdgState = "${config.xdg.stateHome}/rex";
in
{
  home.packages = [
    (pkgs.writeShellApplication {
      name = "rex-file-picker";
      runtimeInputs = with pkgs; [
        bash
        bat
        coreutils
        fd
        fzf
        jq
        ripgrep
        tree
      ];
      text = ''
        export REX_GREP_PREVIEW=${../tmux/scripts/grep-preview.sh}
        ${builtins.readFile ./file-picker.sh}
      '';
    })
  ];

  # The GUI and shells with XDG_STATE_HOME must reuse the same Rex and tsnet identities.
  xdg.stateFile."rex" = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    source = config.lib.file.mkOutOfStoreSymlink macState;
  };

  home.activation.prepareRexState = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
    lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
      macState=${lib.escapeShellArg macState}
      xdgState=${lib.escapeShellArg xdgState}
      if [[ ! -e "$macState" && ! -L "$macState" && -d "$xdgState" && ! -L "$xdgState" ]]; then
        # Preserve a CLI-only installation. If both exist, Home Manager backs up the XDG tree.
        run mkdir -p "$(dirname "$macState")"
        run mv -T "$xdgState" "$macState"
      else
        run mkdir -p -m 700 "$macState"
      fi
    ''
  );

  xdg.configFile."rex/init.lua" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/rex/init.lua";
  };
  xdg.configFile."rex/themes/tokyonight_night" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/rex/tokyonight_night";
  };
}
