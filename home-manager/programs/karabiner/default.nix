{
  config,
  ...
}:
{
  # Karabiner-Elements rewrites karabiner.json atomically, which breaks a file symlink.
  # Link the whole directory instead, as the Karabiner docs recommend.
  home.file.".config/karabiner" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/home-manager/programs/karabiner/config";
  };
}
