{
  pkgs,
  lib,
  config,
  ...
}:
{
  system.stateVersion = 5;
  system.primaryUser = "shuntaka";
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  security.sudo.extraConfig = ''
    shuntaka ALL = (ALL) NOPASSWD: ALL
  '';
  security.pam.services.sudo_local.touchIdAuth = true;
  homebrew = {
    enable = true;
    onActivation = {
      autoUpdate = true;
    };
    taps = [
      {
        name = "shuntaka9576/tap";
        clone_target = "https://github.com/shuntaka9576/homebrew-tap.git";
        force_auto_update = true;
      }
      {
        name = "kayac/tap";
        clone_target = "https://github.com/kayac/homebrew-tap";
        force_auto_update = true;
      }
      {
        name = "microsoft/apm";
        clone_target = "https://github.com/microsoft/homebrew-apm";
        force_auto_update = true;
      }
      {
        name = "helvesec/rmux";
        clone_target = "https://github.com/Helvesec/homebrew-rmux";
        force_auto_update = true;
      }
      {
        name = "atomicjar/tap";
        clone_target = "https://github.com/atomicjar/homebrew-tap";
        force_auto_update = true;
      }
      {
        name = "babarot/tap";
        clone_target = "https://github.com/babarot/homebrew-tap";
        force_auto_update = true;
      }
      {
        name = "stablyai/orca";
        clone_target = "https://github.com/stablyai/homebrew-orca";
        force_auto_update = true;
      }
    ];
    brews = [
      "shuntaka9576/tap/blocc"
      "shuntaka9576/tap/trr"
      "shuntaka9576/tap/ddbrew"

      "kayac/tap/ecspresso"
      "microsoft/apm/apm"
      "helvesec/rmux/rmux"
      "babarot/tap/rex-workspaces"
      "docker-credential-helper"
      "postgresql"
      "pstree"
      "watch"
      "btop"
      "htop"
      "actionlint"
      "libsixel"
      "hermes-agent"
    ];
    casks = [
      "windsurf"
      "figma"
      "oracle-jdk"
      "visual-studio-code"
      "aws-vault"
      "drawio"
      "ghostty"
      "google-chrome"
      "1password"
      "1password-cli"
      "daisydisk"
      "cursor"
      "insomnia"
      "kiro"
      "instantview"
      "ollama"
      "rancher"
      "raspberry-pi-imager"
      "slack"
      "tailscale"
      "wireshark"
      "zap"
      "zoom"
      "mysqlworkbench"
      "chatgpt"
      "claude"
      "cleanshot"
      "alacritty"
      "obsidian"
      "wezterm"
      "screen-studio"
      "termius"
      "windows-app"
      "aqua-voice"
      "codex-app"
      "plamo-translate"
      "keycastr"
      "karabiner-elements"
      "kiro-cli"
      "grok-build"
      "google-drive"
      "microsoft-teams"
      "atomicjar/tap/testcontainers-desktop"
      "shuntaka9576/tap/agentoast"
      "stablyai/orca/orca"
      "rex-app"
      "antigravity"
      "antigravity-ide"
      "etcher"
    ];
    masApps = {
      "Kindle" = 302584613;
      "CompareMerge" = 478570084;
      "Xcode" = 497799835;
      "Developer" = 640199958;
      "Keynote" = 409183694;
      "Numbers" = 409203825;
      "Pages" = 409201541;
      "LINE" = 539883307;
      "Brother iPrint&Scan" = 1193539993;
    };
  };

  # Homebrew 6.0+ refuses to load formulae/casks from untrusted non-official taps.
  # extraActivation runs before the homebrew activation script, so trust them here.
  # Replace with homebrew.taps `trusted = true` once nix-darwin#1789 is merged.
  system.activationScripts.extraActivation.text = ''
    if [ -f /opt/homebrew/bin/brew ]; then
      echo >&2 "Trusting Homebrew taps..."
      PATH="/opt/homebrew/bin:$PATH" \
      sudo \
        --preserve-env=PATH \
        --user=shuntaka \
        --set-home \
        /opt/homebrew/bin/brew trust --tap ${lib.escapeShellArgs (map (t: t.name) config.homebrew.taps)}
    fi
  '';

  system.keyboard = {
    enableKeyMapping = true;
    remapCapsLockToControl = true;
  };

  system.defaults = {
    NSGlobalDomain.AppleShowAllExtensions = true;
    finder = {
      AppleShowAllFiles = true;
      AppleShowAllExtensions = true;
      CreateDesktop = false;
    };
    WindowManager = {
      EnableStandardClickToShowDesktop = false;
      StandardHideDesktopIcons = true;
    };
    dock = {
      autohide = true;
      show-recents = false;
      orientation = "left";
      tilesize = 48;
      magnification = true;
      largesize = 64;
      mineffect = "genie";
      minimize-to-application = true;
      launchanim = true;
      show-process-indicators = true;
      persistent-apps = [
        "/System/Library/CoreServices/Finder.app"
        "/System/Applications/App Store.app"
        "/System/Applications/System Settings.app"
        "/System/Applications/Utilities/Activity Monitor.app"
        "/Applications/WezTerm.app"
        "/Applications/Google Chrome.app"
        "/Applications/Codex.app"
      ];
    };

    # メニューバーの並び順（左 → 右）
    #   Agentoast → Paco → Aqua Voice → Sound → Battery → Cloudflare WARP → Wi-Fi → (Control Center, Clock)
    # 値は右端からの距離(px)。大きいほど左に配置される。
    # 表示/非表示は System Settings > Menu Bar で管理（保護領域に保存されるため nix では管理不可）。
    CustomUserPreferences = {
      "jp.kiok.paco"."NSStatusItem Preferred Position Item-0" = 382;
      "com.shuntaka.agentoast"."NSStatusItem Preferred Position Item-0" = 419;
      "com.electron.aqua-voice"."NSStatusItem Preferred Position b4aa937a-bdca-4a94-b636-56bae20bc43c" =
        345;
      "com.apple.controlcenter" = {
        "NSStatusItem Preferred Position Sound" = 307;
        "NSStatusItem Preferred Position Battery" = 265;
        "NSStatusItem Preferred Position WiFi" = 185;
      };
      "com.cloudflare.1dot1dot1dot1.macos"."NSStatusItem Preferred Position Item-0" = 223;
    };
  };
}
