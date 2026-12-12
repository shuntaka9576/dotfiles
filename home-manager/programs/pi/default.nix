{ config, ... }:
{
  home.file.".pi/agent/settings.json" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/pi/settings.json";
  };
  home.file.".pi/agent/AGENTS.md" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/pi/AGENTS.md";
  };
  home.file.".pi/agent/themes/tokyonight_storm.json" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/pi/themes/tokyonight_storm.json";
  };
  home.file.".pi/agent/extensions/agentoast.ts" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/pi/extensions/agentoast.ts";
  };
}
