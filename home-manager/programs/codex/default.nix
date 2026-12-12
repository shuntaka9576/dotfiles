{
  config,
  lib,
  pkgs,
  ...
}:

{
  home.file.".codex/AGENTS.md" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/codex/AGENTS.md";
    force = true;
  };
  home.file.".codex/hooks.json" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/codex/hooks.json";
    force = true;
  };
}
