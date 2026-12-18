{ config, pkgs, ... }:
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

  xdg.configFile."rex/init.lua" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/rex/init.lua";
  };
  xdg.configFile."rex/themes/tokyonight_night" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/rex/tokyonight_night";
  };
}
