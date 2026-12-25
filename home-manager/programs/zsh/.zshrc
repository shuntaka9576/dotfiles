# Cache shell init scripts for faster startup (~600ms saved)
_zsh_cache_dir="$HOME/.cache/zsh-init"
[[ -d "$_zsh_cache_dir" ]] || mkdir -p "$_zsh_cache_dir"

# fzf (cached)
if [[ $options[zle] = on ]]; then
  _fzf_cache="$_zsh_cache_dir/fzf.zsh"
  if [[ ! -s "$_fzf_cache" ]]; then
    fzf --zsh > "$_fzf_cache"
  fi
  source "$_fzf_cache"
fi

# mise (cached)
_mise_cache="$_zsh_cache_dir/mise.zsh"
if [[ ! -s "$_mise_cache" ]]; then
  mise activate zsh > "$_mise_cache"
fi
source "$_mise_cache"

# kubernetes (kubectl/k9s/helm completion cached + KUBECONFIG)
export KUBECONFIG=~/.kube/config-mycluster
for _k8s_cmd in kubectl k9s helm; do
  if command -v "$_k8s_cmd" >/dev/null 2>&1; then
    _k8s_cache="$_zsh_cache_dir/${_k8s_cmd}.zsh"
    if [[ ! -s "$_k8s_cache" ]]; then
      "$_k8s_cmd" completion zsh > "$_k8s_cache"
    fi
    source "$_k8s_cache"
  fi
done
unset _k8s_cmd _k8s_cache
command -v kubectl >/dev/null 2>&1 && compdef __start_kubectl k

# Custom prompt (Pure-like without git)
setopt PROMPT_SUBST
zmodload zsh/datetime

_prompt_exec_time=""

_get_branch() {
  git branch --show-current 2>/dev/null
}

_get_time_ms() {
  printf '%s' "$(date +%H:%M:%S).$(printf '%03d' $((EPOCHREALTIME * 1000 % 1000)))"
}

preexec() {
  _prompt_start_time=$EPOCHREALTIME
}

precmd() {
  # Rex 1.0.1 workaround: the input cursor could disappear in Claude Code and
  # Codex even while Rex reported cursor_visible=true. Reapply a steady orange
  # block at each prompt so it is set before launch and restored after exit.
  if [[ ${TERM_PROGRAM:-} == rex && -z ${TMUX:-} && -t 1 ]]; then
    printf '\033[?25h\033[2 q\033]12;#ff9e64\007'
  fi

  if [[ -n $_prompt_start_time ]]; then
    local elapsed_ms=$(printf '%.0f' $(( (EPOCHREALTIME - _prompt_start_time) * 1000 )))
    if [[ $elapsed_ms -ge 1000 ]]; then
      _prompt_exec_time="$(printf '%.3f' $(( elapsed_ms / 1000.0 )))s "
    else
      _prompt_exec_time="${elapsed_ms}ms "
    fi
  else
    _prompt_exec_time=""
  fi
  unset _prompt_start_time
}

PROMPT='
%F{blue}%~%f %F{yellow}$(_get_branch)%f %F{242}$(_get_time_ms)%f %F{magenta}${_prompt_exec_time}%f
%F{magenta}$%f '
RPROMPT=''

export GHQ_ROOT=~/repos

if [[ "$(uname)" == "Darwin" ]]; then
  export LIBRARY_PATH="$LIBRARY_PATH:/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk/usr/lib"
fi

# fzf in a split below the current pane (like fzf-tmux's default layout).
# tmux: fzf-tmux. Rex: `rex split --wait` with fzf reading/writing through files. Otherwise: plain fzf.
function fzf-pane() {
  if [[ -n $TMUX ]]; then
    fzf-tmux "$@"
    return
  fi
  if [[ -z $REX_BLOCK ]] || (( ! $+commands[rex] )); then
    fzf "$@"
    return
  fi

  local dir
  dir=$(mktemp -d "${TMPDIR:-/tmp}/fzf-pane.XXXXXX") || return
  if ! mkfifo "$dir/in"; then
    rmdir -- "$dir"
    return 1
  fi
  # Stream the candidates as fzf-tmux does, so fzf starts before the input ends
  { cat >"$dir/in" } <&0 &!
  local writer=$!

  rex split -b "$REX_BLOCK" --split=below --ratio 50 --cwd "$PWD" --label fzf --wait \
    -- /bin/sh -c 'in=$1 out=$2; shift 2; exec fzf "$@" <"$in" >"$out"' fzf-pane "$dir/in" "$dir/out" "$@" \
    </dev/null >/dev/null 2>"$dir/err"
  local st=$?

  # Unblock the writer if fzf never opened the FIFO (e.g. the split failed)
  kill $writer 2>/dev/null
  if [[ -f $dir/out ]]; then
    cat -- "$dir/out"
  else
    # fzf never started: show why. Otherwise rex only reports fzf's exit status (Esc, no match).
    cat -- "$dir/err" >&2
  fi
  rm -f -- "$dir/in" "$dir/out" "$dir/err"
  rmdir -- "$dir"
  return $st
}

function ghq-fzf() {
  local target_dir=$(ghq list | fzf-pane --reverse --query="$LBUFFER")
  local ghq_root=$(ghq root)

  if [ -n "$target_dir" ]; then
    local full_path="${ghq_root}/${target_dir}"

    if [ -d "${full_path}/.bare" ]; then
      local default_branch=$(git -C "${full_path}/.bare" symbolic-ref HEAD 2>/dev/null | sed 's|refs/heads/||')
      local target=""

      if [ -n "$default_branch" ] && [ -d "${full_path}/${default_branch}" ]; then
        target="${full_path}/${default_branch}"
      else
        local worktrees=()
        while IFS= read -r line; do
          [ -n "$line" ] && worktrees+=("$line")
        done < <(git -C "${full_path}/.bare" worktree list --porcelain \
          | awk '/^worktree /{ path=substr($0,10) } /^bare$/{ path="" } /^$/ && path{ print path }')

        if [ ${#worktrees[@]} -eq 1 ]; then
          target="${worktrees[1]}"
        elif [ ${#worktrees[@]} -gt 1 ]; then
          target=$(printf '%s\n' "${worktrees[@]}" | fzf-pane --reverse --prompt="worktree> ")
        fi
      fi

      if [ -n "$target" ]; then
        BUFFER="cd ${target}"
      else
        BUFFER="cd ${full_path}"
      fi
    else
      BUFFER="cd ${full_path}"
    fi
    zle accept-line
  fi

  zle reset-prompt
}

zle -N ghq-fzf
bindkey "^q" ghq-fzf

# fd cd
function fd-fzf() {
  local target_dir=$(fd -t d -I -H -E ".git"| fzf-tmux --reverse --query="$LBUFFER")
  local current_dir=$(pwd)

  if [ -n "$target_dir" ]; then
    BUFFER="cd ${current_dir}/${target_dir}"
    zle accept-line
  fi

  zle reset-prompt
}
zle -N fd-fzf
bindkey "^n" fd-fzf

function chathist-widget() {
  local preview_cmd='chathist pick {1} --stdout | glow -s dark -w ${FZF_PREVIEW_COLUMNS:-80}'
  local preview_cmd_w='chathist pick -w {1} --stdout | glow -s dark -w ${FZF_PREVIEW_COLUMNS:-80}'
  local preview_cmd_all='chathist pick --all {1} --stdout | glow -s dark -w ${FZF_PREVIEW_COLUMNS:-80}'
  local h='enter:resume / ctrl-o:open-slack / ctrl-t:template'

  while true; do
    local result=$(chathist list | fzf --tmux center,90%,90% --multi --reverse --freeze-right=1 \
      --delimiter=$'\t' \
      --with-nth=2.. \
      --expect=ctrl-o,ctrl-t \
      --header "$h | mode: current-project / ctrl-s:worktree / ctrl-a:all" \
      --preview "$preview_cmd" \
      --preview-window 'right:60%:wrap' \
      --bind "ctrl-s:reload(chathist list -w)+change-preview($preview_cmd_w)+change-header($h | mode: cross-worktree / ctrl-a:all / ctrl-r:project)" \
      --bind "ctrl-a:reload(chathist list --all)+change-preview($preview_cmd_all)+change-header($h | mode: all-repos / ctrl-s:worktree / ctrl-r:project)" \
      --bind "ctrl-r:reload(chathist list)+change-preview($preview_cmd)+change-header($h | mode: current-project / ctrl-s:worktree / ctrl-a:all)" \
      --bind 'shift-up:preview-up,shift-down:preview-down' \
      --bind 'ctrl-u:preview-half-page-up,ctrl-d:preview-half-page-down')

    [ -z "$result" ] && break

    local key=$(echo "$result" | head -1)
    local selection=$(echo "$result" | tail -n +2 | cut -f1)
    [ -z "$selection" ] && break

    case "$key" in
      "")
        local session_id=$(echo "$selection" | head -1)
        chathist insert --all "$session_id" 2>/dev/null
        BUFFER="c --resume $session_id"
        zle accept-line
        break
        ;;
      ctrl-o)
        echo "$selection" | chathist pick -w -t slack
        ;;
      ctrl-t)
        local template=$(chathist pick --list-templates | fzf --tmux center,30%,30% --reverse --prompt="Template: ")
        [ -z "$template" ] && continue
        echo "$selection" | chathist pick -w -t "$template"
        ;;
    esac
  done

  zle reset-prompt
}

zle -N chathist-widget
bindkey "^h" chathist-widget

# select history
function select-history() {
  BUFFER=$(history -n -r 1 | fzf-tmux --reverse --no-sort +m --query "$LBUFFER" --prompt="History > ")
  CURSOR=$#BUFFER
}
zle -N select-history
bindkey '^r' select-history

# pet settings
function pet-select() {
  BUFFER=$(pet search --query "$LBUFFER")
  CURSOR=$#BUFFER
  zle redisplay
}
zle -N pet-select
stty -ixon
bindkey '^s' pet-select

[ -f "$HOME/.ghcup/env" ] && . "$HOME/.ghcup/env"

export PATH="$HOME/.local/bin:$PATH"
export PATH="$HOME/go/bin:$PATH"
export VISUAL="nvim"
export CLAUDE_CONFIG_DIR="$HOME/.config/claude"
export PLAYWRIGHT_MCP_OUTPUT_DIR="/tmp/playwright-cli"
export PATH="/opt/homebrew/opt/php@7.4/bin:$PATH"
# export PATH="$HOME/.cargo/bin:$PATH"

# pnpm global (prepend before Nix profile so `pnpm add -g` packages take precedence)
export PNPM_HOME="$HOME/.local/share/pnpm"
export PATH="$PNPM_HOME:$PATH"

export CC=/usr/bin/clang

export AWS_ASSUME_ROLE_TTL=12h
# aws-vault completion
# The upstream script (--completion-script-zsh) passes the command name itself to
# --completion-bash, which makes kingpin always return subcommands. Pass args only.
_aws-vault() {
  # aws-vault exec [flags] <profile> [--] <cmd> ... → complete <cmd> as a normal command
  if [[ $words[2] == exec ]]; then
    local i=3 profile_idx=0
    while (( i < CURRENT )); do
      case $words[i] in
        -d|-t|--duration|--mfa-token|--region|--backend|--prompt|--keychain) (( i += 2 )); continue ;;
        -*) ;;
        *) profile_idx=$i; break ;;
      esac
      (( i++ ))
    done
    if (( profile_idx > 0 )); then
      local start=$(( profile_idx + 1 ))
      [[ $words[start] == -- ]] && (( start++ ))
      if (( CURRENT >= start )); then
        shift $(( start - 1 )) words
        (( CURRENT -= start - 1 ))
        _normal
        return
      fi
    fi
  fi

  local -a matches
  matches=(${(f)"$(aws-vault --completion-bash "${(@)words[2,CURRENT]}" 2>/dev/null)"})
  compadd -a matches
  if [[ $compstate[nmatches] -eq 0 && $words[CURRENT] != -* ]]; then
    _files
  fi
}
compdef _aws-vault aws-vault

# tab complete disable
unsetopt BEEP

# for rustup
# . "$HOME/.cargo/env"

export SSH_AUTH_SOCK=~/Library/Group\ Containers/2BUA8C4S2C.com.1password/t/agent.sock
# source ~/.config/op/plugins.sh

# awscli2
export AWS_PAGER=""

# git push -f を --force-with-lease に置き換え
function git() {
  if [[ "$1" == "push" ]]; then
    shift
    local args=()
    for arg in "$@"; do
      if [[ "$arg" == "-f" || "$arg" == "--force" ]]; then
        args+=("--force-with-lease")
      else
        args+=("$arg")
      fi
    done
    command git push "${args[@]}"
  else
    command git "$@"
  fi
}

eval "$(wt config shell init zsh)"

# 1password signin with fzf
# function ops() {
#   local selected=$(op account list --format=json | jq -r '.[] | "\(.url) - \(.email)"' | fzf-tmux --reverse)
#
#   if [ -n "$selected" ]; then
#     local account=$(echo "$selected" | cut -d'.' -f1)
#     op signin --account "$account"
#   fi
# }
