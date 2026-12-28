{
  pkgs,
  aliases,
  security ? "/usr/bin/security",
  gh ? pkgs.lib.getExe pkgs.gh,
}:
let
  inherit (pkgs) lib writeShellApplication;
  githubOwner = "shuntaka9576";
  item = "-a ${githubOwner} -s github-ai-development";

  readToken = ''
    set +x
    unset token GH_TOKEN GITHUB_TOKEN
    read_token() {
      if ! token=$(${security} find-generic-password ${item} -w) || [[ -z "$token" ]]; then
        echo "GitHub PAT unavailable. Check Keychain or run ai-github-setup in a Mac terminal." >&2
        return 1
      fi
    }
  '';

  helper = writeShellApplication {
    name = "git-credential-ai-github";
    text = ''
      ${readToken}
      [[ ''${1:-} == get ]] || exit 0
      protocol=""
      host=""
      path=""
      while IFS= read -r line && [[ -n "$line" ]]; do
        case "$line" in
          protocol=*) protocol=''${line#*=} ;;
          host=*) host=''${line#*=} ;;
          path=*) path=''${line#*=} ;;
        esac
      done
      if [[ "$protocol" != https || "$host" != github.com || "$path" != ${githubOwner}/?* ]]; then
        echo "Refusing Git credentials outside github.com/${githubOwner}/" >&2
        printf 'quit=true\n\n'
      elif read_token; then
        printf 'username=${githubOwner}\npassword=%s\n\n' "$token"
      else
        printf 'quit=true\n\n'
      fi
    '';
  };

  gitConfig = pkgs.writeText "ai-github.gitconfig" ''
    [url "https://github.com/${githubOwner}/"]
      insteadOf = git@github.com:${githubOwner}/
      insteadOf = ssh://git@github.com/${githubOwner}/
      # Outrank the global HTTPS-to-SSH rule for this owner.
      insteadOf = https://github.com/${githubOwner}/
    [credential "https://github.com"]
      helper =
      helper = ${lib.getExe helper}
      useHttpPath = true
    [protocol "ssh"]
      allow = never
  '';

  privateGh = writeShellApplication {
    name = "gh";
    text = ''
      ${readToken}
      if [[ "''${1:-}" == auth ]]; then
        echo 'Use ai-github-setup --check to verify the development account.' >&2
        exit 2
      fi
      read_token
      export GH_TOKEN="$token"
      exec ${gh} "$@"
    '';
  };

  setup = writeShellApplication {
    name = "ai-github-setup";
    text = ''
      set +x
      case "$*" in
        "") ${security} add-generic-password -U ${item} -w ;;
        --check) ;;
        *) echo 'Usage: ai-github-setup [--check]' >&2; exit 2 ;;
      esac
      login=$(${lib.getExe privateGh} api --hostname github.com user --jq .login)
      if [[ "$login" != ${githubOwner} ]]; then
        echo 'Expected the GitHub account ${githubOwner}.' >&2
        exit 1
      fi
      echo 'GitHub PAT verified for ${githubOwner}.'
    '';
  };

  launcher =
    name: command:
    writeShellApplication {
      inherit name;
      text = ''
        unset GH_TOKEN GITHUB_TOKEN
        count=''${GIT_CONFIG_COUNT:-0}
        if [[ ! "$count" =~ ^[0-9]{1,9}$ ]]; then
          echo "Invalid GIT_CONFIG_COUNT" >&2
          exit 2
        fi
        count=$((10#$count))
        export "GIT_CONFIG_KEY_$count=include.path" "GIT_CONFIG_VALUE_$count=${gitConfig}"
        export GIT_CONFIG_COUNT=$((count + 1)) GIT_TERMINAL_PROMPT=0
        export PATH="${privateGh}/bin:$PATH"
        ${command}
      '';
    };
  dev = launcher "dev" ''
    case "''${1:-}" in
      c) shift; exec ${aliases.c} "$@" ;;
      co) shift; exec ${aliases.co} "$@" ;;
      a) shift; exec ${aliases.a} "$@" ;;
      # Reuse the same Git config and private gh for one command in an existing session.
      git|gh) exec "$@" ;;
      *) echo 'Usage: dev {c|co|a|git|gh} [args...]' >&2; exit 2 ;;
    esac
  '';
in
pkgs.symlinkJoin {
  name = "ai-github";
  paths = [
    setup
    dev
    (launcher "claude-dev" ''exec claude "$@"'')
    (launcher "codex-dev" ''exec codex "$@"'')
    (launcher "agy-dev" ''exec agy "$@"'')
  ];
}
