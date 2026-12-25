{
  pkgs,
  system,
  leanwisp-pkg,
  ...
}:
let
  cloudinaryCli = pkgs.callPackage ./cloudinary-cli.nix { };
in
{
  home.packages =
    with pkgs;
    [
      gnumake
      gcc
      mysql84
      code2prompt
      duckdb
      go
      jq
      shellcheck
      wget
      duckdb
      ripgrep
      eza
      bat
      glow
      # gitui
      stylua
      taplo
      cargo-edit
      cargo-watch
      sqlx-cli
      cargo-make
      lefthook
      gitleaks
      semgrep
      docker
      tokei
      ghq

      awscli2
      (writeShellApplication {
        name = "aws-login";
        runtimeInputs = [ awscli2 ];
        text = ''
          profile=''${1-private}
          if (( $# > 1 )) || [[ "$profile" == -* || -z "$profile" ]]; then
            echo 'Usage: aws-login [profile] (default: private)' >&2
            exit 2
          fi
          # Device authorization lets Safari on the phone approve the Mac's CLI session.
          aws sso login --profile "$profile" --use-device-code --no-browser
          aws sts get-caller-identity --profile "$profile" --no-cli-pager >/dev/null
          printf 'AWS access verified for profile %s.\n' "$profile"
        '';
      })
      hey
      google-java-format
      goreleaser
      zenn-cli
      fontconfig
      lua
      typst
      luarocks
      tree-sitter
      yamlfmt
      # rust-bin.beta.latest.default
      # rustup
      nixfmt
      nh
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
      noto-fonts-color-emoji
      nerd-fonts.hack
      plemoljp-nf
      ngrok
      go-jsonnet
      ssm-session-manager-plugin
      kubectl
      kubernetes-helm
      kubectx
      k9s
      shfmt
      nkf
      bruno
      zizmor
      herdr
      cloudinaryCli
      elan
      leanwisp-pkg
    ]
    ++ lib.optionals (system == "aarch64-darwin") [ reattach-to-user-namespace ];

  fonts.fontconfig = {
    enable = true;
    defaultFonts = pkgs.lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      serif = [
        "Noto Serif"
        "Noto Color Emoji"
      ];
      sansSerif = [
        "Noto Sans CJK JP"
        "Noto Sans"
        "Noto Color Emoji"
      ];
      monospace = [
        "Noto Sans Mono"
        "Noto Color Emoji"
      ];
      emoji = [ "Noto Color Emoji" ];
    };
  };
}
