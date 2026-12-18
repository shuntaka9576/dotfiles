{
  username,
  homeDirectory,
  lib,
  ...
}:
{
  home = {
    inherit username;
    homeDirectory = lib.mkForce homeDirectory;
    stateVersion = "24.11";
    enableNixpkgsReleaseCheck = false;
  };

  xdg.enable = true;

  imports = [
    ./programs/agent/default.nix
    ./programs/alacritty/default.nix
    ./programs/antigravity/default.nix
    ./programs/bun/default.nix
    ./programs/cargo/default.nix
    ./programs/claude/default.nix
    ./programs/codex/default.nix
    ./programs/copilot/default.nix
    ./programs/deno/default.nix
    ./programs/direnv/default.nix
    ./programs/fzf/default.nix
    ./programs/gh/default.nix
    ./programs/haskell/default.nix
    ./programs/git/default.nix
    ./programs/lazygit/default.nix
    ./programs/kiro/default.nix
    ./programs/karabiner/default.nix
    ./programs/memo/default.nix
    ./programs/mise/default.nix
    ./programs/nvim/default.nix
    ./programs/opencode/default.nix
    ./programs/packages/default.nix
    ./programs/pet/default.nix
    ./programs/pi/default.nix
    ./programs/pnpm/default.nix
    ./programs/rex/default.nix
    ./programs/rmux/default.nix
    ./programs/stylua/default.nix
    ./programs/tmux/default.nix
    ./programs/vhs/default.nix
    ./programs/vibe-kanban/default.nix
    ./programs/vscode/default.nix
    ./programs/wezterm/default.nix
    ./programs/worktrunk/default.nix
    ./programs/zellij/default.nix
    ./programs/zsh/default.nix
  ];

  programs.home-manager.enable = true;

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      cores = 0;
      trusted-users = [ username ];
    };

    gc = {
      automatic = true;
      dates = "daily";
      options = "--delete-older-than 3d";
    };
  };
}
