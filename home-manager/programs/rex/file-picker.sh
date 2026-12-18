server=$1
session_id=$2
block_id=$3
source_cwd=$4
source_pid=$5
path_style=$6

# Rex may fall back to HOME if the directory disappears before the block starts.
cd -- "$source_cwd" || exit 1

preview_path() {
  local query=$1 path=./$2
  if [[ -d $path ]]; then
    tree -C -- "$path" | head -n 30
  elif [[ $FZF_PROMPT == Grep* ]]; then
    bash "$REX_GREP_PREVIEW" "$query" "$path"
  else
    bat --style=numbers --color=always --paging=never -- "$path"
  fi
}
export -f preview_path

finish_picker() {
  # Restore focus before the floating block exits, unless the user moved away.
  if rex -S "$server" --autostart=false api call -s "$session_id" session.view |
    jq -e --arg picker "$REX_BLOCK" --arg origin "$block_id" '
      .active_window_id as $active | .windows[] |
      select(.window_id == $active and .focused_block_id == $picker) |
      any(.layers[].blocks[]; .block_id == $origin)
    ' >/dev/null; then
    rex -S "$server" --autostart=false block focus -s "$session_id" -- "$block_id" || true
  fi
  rm -- "$selection"
}
selection=$(mktemp)
trap finish_picker EXIT

fd_cmd=(fd --print0 --strip-cwd-prefix --hidden --follow --type f --type d --exclude .git --exclude .DS_Store)
status=0
fzf --read0 --print0 --multi --reverse --freeze-right=1 \
  --with-shell 'bash -c' --preview-window 'right:50%' --preview 'preview_path {q} {}' \
  --prompt 'Files> ' --header 'C-s: toggle grep mode' \
  --bind 'tab:toggle' --bind 'start:unbind(change)' \
  --bind "change:reload:rg --null --files-with-matches --hidden --glob '!.git' --color=never -- {q} 2>/dev/null || true" \
  --bind "ctrl-s:transform:[[ \$FZF_PROMPT == \"Files> \" ]] && echo \"change-prompt(Grep> )+disable-search+clear-query+reload(:)+rebind(change)\" || echo \"change-prompt(Files> )+enable-search+clear-query+unbind(change)+reload(${fd_cmd[*]})\"" \
  < <("${fd_cmd[@]}") >"$selection" || status=$?
case $status in
0) ;;
1 | 130) exit 0 ;;
*) exit "$status" ;;
esac

output=''
while IFS= read -r -d '' path; do
  # A leading dash must not become a command-line option in the target shell.
  [[ $path != -* ]] || path=./$path
  printf -v escaped '%q' "$path"
  if [[ $path_style == mention ]]; then
    output+="@$escaped "
  else
    output+="$escaped "
  fi
done <"$selection"
[[ -n $output ]] || exit 0

# The user may have changed directories or exited an app while fzf was open.
if ! rex -S "$server" --autostart=false block call -s "$session_id" -b "$block_id" process |
  jq -e --arg cwd "$source_cwd" --argjson pid "$source_pid" \
    '.foreground | .cwd == $cwd and .pid == $pid' >/dev/null; then
  printf '%s\n' 'File Picker: the originating terminal changed while the picker was open.' >&2
  exit 1
fi

rex -S "$server" --autostart=false send -s "$session_id" -b "$block_id" -- "$output"
