{ config, ... }:
{
  xdg.configFile."rex/init.lua" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/rex/init.lua";
  };
  xdg.configFile."rex/themes/tokyonight_night" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/rex/tokyonight_night";
  };
}
