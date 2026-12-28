{
  pkgs,
  lib,
  ...
}:
let
  # The shuntaka command (shuntaka-dev/tools/shuntaka-cli). The tagpr workflow of
  # shuntaka-dev builds it for macOS arm64 and attaches it to every release, so this only
  # installs the prebuilt binary and never compiles Rust locally.
  shuntaka = pkgs.stdenvNoCC.mkDerivation {
    inherit (pkgs.sources.shuntaka) pname version src;
    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;
    # Leave the signed release binary untouched (stripping would invalidate its signature)
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      install -Dm755 shuntaka $out/bin/shuntaka
      runHook postInstall
    '';
    meta = {
      description = "Preview blog articles with the same HTML and styles as shuntaka.dev";
      homepage = "https://github.com/shuntaka9576/shuntaka-dev/tree/main/tools/shuntaka-cli";
      platforms = [ "aarch64-darwin" ];
      mainProgram = "shuntaka";
    };
  };
in
{
  home.packages = lib.optionals (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") [
    shuntaka
  ];
}
