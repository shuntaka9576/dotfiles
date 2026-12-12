{ config, ... }:
{
  home.file.".gemini/config/hooks.json" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/antigravity/hooks.json";
  };
}
