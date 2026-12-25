{ config, pkgs, ... }:
{
  home.packages = pkgs.lib.optional pkgs.stdenv.hostPlatform.isDarwin (
    import ./agent.nix {
      inherit pkgs;
      aliases = config.programs.zsh.shellAliases;
    }
  );

  programs.gh = {
    enable = true;
    gitCredentialHelper = {
      enable = false;
    };
    settings = {
      git_protocol = "ssh";
      aliases = {
        co = "pr checkout";
        pv = "pr view";
        see = "browse";
      };
      editor = "nvim";
    };
  };
}
