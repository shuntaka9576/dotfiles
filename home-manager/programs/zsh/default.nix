{
  pkgs,
  username,
  config,
  ...
}:
let
  claudeBase = "claude --chrome --dangerously-skip-permissions --enable-auto-mode";
  agyBase = "agy --dangerously-skip-permissions";
in
{
  programs.zsh = {
    enable = true;
    dotDir = config.home.homeDirectory;
    enableCompletion = true;
    shellAliases = {
      rm = "rm";
      # NOTE: Stopped passing /plan because it pollutes conversation history
      # c = "claude --chrome --dangerously-skip-permissions <<< '/plan'";
      a = agyBase;
      c = claudeBase;
      co = "codex";
      cm = "cargo make";
      o = "opencode";
      n = "nvim";
      l = "lazygit";
      ls = "eza";
      ll = "eza -ahl --git";
      t = "tmux -2";
      tree = "eza -T --git-ignore";
      ne = "nix eval -f";
      me = "memo e";
      mn = "cd ~/repos/github.com/shuntaka9576/memo && memo new";
      tka = "tmux kill-server";
      rks = "rex server stop --discard";
      "..." = "cd ../..";
      ecs = "ecspresso";
      k = "kubectl";
      aic = "bash ~/dotfiles/home-manager/programs/lazygit/ai-commit.sh";
      wsc = "wt switch --create";
      wd = ''
        DEPLOY_PATH=$(wt list --format=json | jq -r '.[] | select(.branch == "deploy") | .path')
        if [ -z "$DEPLOY_PATH" ]; then
          echo "deploy worktree not found. Creating..."
          wt switch --create deploy --no-cd -y
          DEPLOY_PATH=$(wt list --format=json | jq -r '.[] | select(.branch == "deploy") | .path')
        fi
        git -C "$DEPLOY_PATH" checkout --detach "$(git rev-parse HEAD)"
      '';
      # --tmux-pane only inside tmux; outside it (e.g. Rex) TMUX_PANE is empty and the flag would lack a value
      an = "agentoast send --badge Done --badge-color green \${TMUX_PANE:+--tmux-pane=$TMUX_PANE}";
      x = ''
        tmux rename-window "$(basename `pwd` | cut -c1-4)";
        tmux new-window -n "n" "zsh -c 'nvim; exec zsh'";
        tmux new-window -n "p";
        WIN_NAME="cc-$(basename `pwd` | cut -c1-4)";
        tmux new-window -n "$WIN_NAME";
        sleep 0.1;
        tmux split-window -h -t "$WIN_NAME";
        sleep 0.1;
        tmux split-window -h -t "$WIN_NAME.1";
        sleep 0.1;
        tmux select-layout -t "$WIN_NAME" even-horizontal;
        sleep 0.1;
        tmux send-keys -t "$WIN_NAME.0" "c" C-m;
        lazygit
      '';
      dt = ''
        print -n "agent [c]laude / code[x] / [o]pencode / [p]i / [a]gy (default: c): ";
        read _agent_choice;
        case "$_agent_choice" in
          x|codex) AGENT_CMD="co" ;;
          o|opencode) AGENT_CMD="o" ;;
          p|pi) AGENT_CMD="pi" ;;
          a|agy) AGENT_CMD="a" ;;
          *) AGENT_CMD="c" ;;
        esac

        _dir=''${PWD:t};
        _toplevel="$(git rev-parse --show-toplevel 2>/dev/null)";
        _repo=''${_toplevel:h:t};
        if [[ "$_dir" == "$_repo" ]]; then
          WIN_NAME=''${_dir[1,15]};
        else
          WIN_NAME="''${_repo[1,3]}-''${_dir#wip-}";
          WIN_NAME=''${WIN_NAME[1,15]};
        fi
        NVIM_PANE=$(tmux display-message -p "#{pane_id}");
        tmux rename-window "$WIN_NAME" \; split-window -v -p 20 -c "$PWD" \; select-pane -t "$NVIM_PANE";
        CLAUDE_TOP=$(tmux split-window -h -p 50 -c "$PWD" -P -F "#{pane_id}");
        CLAUDE_BOTTOM=$(tmux split-window -h -p 50 -c "$PWD" -P -F "#{pane_id}");
        tmux send-keys -t "$NVIM_PANE" "nvim +'autocmd VimEnter * ++once NvimTreeToggle'" C-m \; send-keys -t "$CLAUDE_TOP" "$AGENT_CMD" C-m \; send-keys -t "$CLAUDE_BOTTOM" "$AGENT_CMD" C-m \; select-pane -t "$CLAUDE_TOP";
      '';
      dc = ''
        _dir=''${PWD:t};
        _toplevel="$(git rev-parse --show-toplevel 2>/dev/null)";
        _repo=''${_toplevel:h:t};
        if [[ "$_dir" == "$_repo" ]]; then
          WIN_NAME=''${_dir[1,15]};
        else
          WIN_NAME="''${_repo[1,3]}-''${_dir#wip-}";
          WIN_NAME=''${WIN_NAME[1,15]};
        fi
        NVIM_PANE=$(tmux display-message -p "#{pane_id}");
        tmux rename-window "$WIN_NAME" \; split-window -v -p 20 -c "$PWD" \; select-pane -t "$NVIM_PANE";
        CLAUDE_TOP=$(tmux split-window -h -p 50 -c "$PWD" -P -F "#{pane_id}");
        CLAUDE_BOTTOM=$(tmux split-window -h -p 50 -c "$PWD" -P -F "#{pane_id}");
        tmux send-keys -t "$NVIM_PANE" "nvim +'autocmd VimEnter * ++once NvimTreeToggle'" C-m \; send-keys -t "$CLAUDE_TOP" "co" C-m \; send-keys -t "$CLAUDE_BOTTOM" "c" C-m \; select-pane -t "$CLAUDE_TOP";
      '';
    };
    autosuggestion.enable = true;
    prezto = {
      enable = true;
      prompt = {
        theme = "off";
      };
    };
    initContent = ''
      ${builtins.readFile ./.zshrc}

      # Prezto's directory module aliases d to "dirs -v".
      (( $+aliases[d] )) && unalias d
      d() {
        if [[ -z "''${REX_BLOCK:-}" ]]; then
          print -u2 'd: run this command inside a Rex terminal'
          return 1
        fi

        local agent_choice agent_cmd dir toplevel repo window_name split_result first_agent second_agent
        print -n "agent [c]laude / code[x] / [o]pencode / [p]i / [a]gy (default: c): "
        read -r agent_choice || return 1
        case "$agent_choice" in
          x|codex) agent_cmd=co ;;
          o|opencode) agent_cmd=o ;;
          p|pi) agent_cmd=pi ;;
          a|agy) agent_cmd=a ;;
          *) agent_cmd=c ;;
        esac

        dir=''${PWD:t}
        if toplevel=$(git rev-parse --show-toplevel 2>/dev/null); then
          repo=''${toplevel:h:t}
          if [[ "$dir" != "$repo" ]]; then
            dir="''${repo[1,3]}-''${dir#wip-}"
          fi
        fi
        window_name=''${dir[1,15]}

        rex window rename -- "$window_name" || return 1
        rex split -b "$REX_BLOCK" --split=below --ratio=5 --cwd "$PWD" --focus=false >/dev/null || return 1
        split_result=$(rex split -b "$REX_BLOCK" --split=right --ratio=50 --cwd "$PWD" \
          --focus=false --keep-open --json) || return 1
        first_agent=$(jq -er '.block_ids[0] | strings | select(length > 0)' <<< "$split_result") || return 1
        split_result=$(rex split -b "$first_agent" --split=right --ratio=50 --cwd "$PWD" \
          --focus=false --keep-open --json) || return 1
        second_agent=$(jq -er '.block_ids[0] | strings | select(length > 0)' <<< "$split_result") || return 1
        rex send -b "$first_agent" "$agent_cmd" || return 1
        rex send-key -b "$first_agent" enter || return 1
        rex send -b "$second_agent" "$agent_cmd" || return 1
        rex send-key -b "$second_agent" enter || return 1

        rex send -b "$REX_BLOCK" "nvim +'autocmd VimEnter * ++once NvimTreeToggle'" || return 1
        rex send-key -b "$REX_BLOCK" enter || return 1
        rex focus -- "$first_agent"
      }

      rka() {
        local output
        output=$(rex --autostart=false "$@" ls -q) || return $?
        local -a ids=(''${(f)output})
        if (( ''${#ids[@]} == 0 )); then
          return 0
        fi
        rex --autostart=false "$@" kill "''${ids[@]}"
      }
    '';
  };
}
