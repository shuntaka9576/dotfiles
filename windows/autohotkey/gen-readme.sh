#!/usr/bin/env bash
# mac-keybindings.ahk の中身を埋め込んだ PowerShell のインストールコマンドを windows/README.md に書き出す。
# README の BEGIN/END マーカーの間を毎回作り直すので、マーカーの内側は直接編集しない。
# PowerShell の $ と Markdown のバッククォートをそのまま書き出すため、シングルクォートの展開警告は無効にする。
# shellcheck disable=SC2016
set -euo pipefail

dir="$(cd "$(dirname "$0")" && pwd)"
ahk="$dir/mac-keybindings.ahk"
readme="$dir/../README.md"
begin='<!-- BEGIN install-command: generated from autohotkey/mac-keybindings.ahk by `make windows-readme` -->'
end='<!-- END install-command -->'

if ! grep -qxF "$begin" "$readme" || ! grep -qxF "$end" "$readme"; then
  echo "error: markers not found in $readme" >&2
  exit 1
fi

# PowerShell の here-string は行頭の '@ で終わるので、スクリプト内にあると壊れる
if grep -q "^'@" "$ahk"; then
  echo "error: $ahk has a line starting with '@" >&2
  exit 1
fi

block="$(mktemp)"
out="$(mktemp)"
trap 'rm -f "$block" "$out"' EXIT

{
  echo '```powershell'
  echo '# AutoHotkey v2 をインストールする'
  echo 'winget install --id AutoHotkey.AutoHotkey -e'
  echo
  echo '# スクリプトをスタートアップフォルダに書き出す (Windows 起動時に自動で実行される)'
  echo "\$path = Join-Path ([Environment]::GetFolderPath('Startup')) 'mac-keybindings.ahk'"
  echo "@'"
  awk 1 "$ahk"
  echo "'@ | Set-Content -Path \$path -Encoding UTF8"
  echo
  echo '# 今すぐ実行する (実行中なら新しい内容で置き換わる)'
  echo 'Invoke-Item $path'
  echo '```'
} >"$block"

awk -v begin="$begin" -v end="$end" -v blockfile="$block" '
  $0 == begin { print; while ((getline line < blockfile) > 0) print line; skip = 1; next }
  $0 == end { skip = 0 }
  !skip { print }
' "$readme" >"$out"

if cmp -s "$out" "$readme"; then
  exit 0
fi
cp "$out" "$readme"
echo "updated $readme"
