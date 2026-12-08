# windows

Windows 側で動かす設定。

```
windows/
└── autohotkey/
    ├── mac-keybindings.ahk   Mac のショートカットを Windows で再現する
    └── gen-readme.sh         この README のインストールコマンドを .ahk から作る
```

## mac-keybindings.ahk

HHKB Studio の Profile3 ([`hardware/hhkb-studio/custom.hks`](../hardware/hhkb-studio/custom.hks)) と組み合わせて、Mac と同じ指の動きで操作できるようにする AutoHotkey v2 スクリプト。

Profile3 では右◇ (Mac の Command の位置) から右 Ctrl を送る。このスクリプトは右 Ctrl との組み合わせを Mac と同じ動作に変換する。左 Ctrl はそのまま通すので、ターミナルの Ctrl+キーには影響しない。

| Mac での操作 | 変換後の Windows の操作 |
|---|---|
| Command + ←/→ | Home / End (行頭/行末) |
| Command + ↑/↓ | Ctrl+Home / Ctrl+End (文頭/文末) |
| Command + Delete | 行頭まで削除 |
| Option + Delete | Ctrl+BS (単語削除) |
| Command + Tab | アプリ切り替え |
| Command + Q | Alt+F4 (終了) |
| Command + Space | Windows 検索 |
| Command + Shift + 4 | 範囲スクリーンショット |
| Control + Space | IME オン/オフ |

HHKB 側の設定は [`hardware/README.md`](../hardware/README.md) の「Windows で使うとき」を参照。

## AutoHotkey のインストールと常駐

AutoHotkey は、キーの組み合わせを別の操作に変換する Windows 用の無料ソフト。`mac-keybindings.ahk` は v2 用なので、v1 では動かない。

### コマンドで設定する

PowerShell に次を貼り付けて実行する。AutoHotkey のインストール、スクリプトの書き出し、自動起動の登録、実行までまとめて行うので、Windows で dotfiles を clone する必要はない。スクリプトを更新したときも、同じコマンドをもう一度実行すれば上書きされる。

<!-- BEGIN install-command: generated from autohotkey/mac-keybindings.ahk by `make windows-readme` -->
```powershell
# AutoHotkey v2 をインストールする
winget install --id AutoHotkey.AutoHotkey -e

# スクリプトをスタートアップフォルダに書き出す (Windows 起動時に自動で実行される)
$path = Join-Path ([Environment]::GetFolderPath('Startup')) 'mac-keybindings.ahk'
@'
#Requires AutoHotkey v2.0
#SingleInstance Force

; HHKB Studio の Profile3 (hardware/hhkb-studio/custom.hks) と組み合わせて、Mac で Profile1 を使うときの操作感を再現する。
; 使い方は windows/README.md を参照。編集したら make windows-readme で README のインストールコマンドを更新する。
; 前提: 右◇ = 右Ctrl (Mac の Command 役)、A の左と右端 = 左Ctrl (Mac の Control 役)。
; 左Ctrl と右Ctrl を区別しているので、ターミナルなどの Ctrl+キーには影響しない。

; --- Command + 矢印 (Fn+右◇+HJKL) ---
>^Left::Send "{Home}"
>^Right::Send "{End}"
>^Up::Send "^{Home}"
>^Down::Send "^{End}"
>^+Left::Send "+{Home}"
>^+Right::Send "+{End}"
>^+Up::Send "^+{Home}"
>^+Down::Send "^+{End}"

; --- 削除 ---
>^Backspace::Send "+{Home}{Backspace}"  ; Command+Delete で行頭まで削除
!Backspace::Send "^{Backspace}"         ; Option+Delete で単語削除 (Windows の Alt+BS は「元に戻す」になるため)

; --- アプリ操作 ---
RCtrl & Tab::AltTab                     ; Command+Tab でアプリ切り替え
>^q::Send "!{F4}"                       ; Command+Q で終了
>^Space::Send "#s"                      ; Command+Space (Spotlight) で Windows 検索
>^+4::Send "#+s"                        ; Command+Shift+4 で範囲スクリーンショット

; --- 入力切り替え ---
<^Space::Send "!``"                     ; Control+Space で IME オン/オフ (英語キーボード設定の Alt+`)
'@ | Set-Content -Path $path -Encoding UTF8

# 今すぐ実行する (実行中なら新しい内容で置き換わる)
Invoke-Item $path
```
<!-- END install-command -->

このコマンドは `gen-readme.sh` が `mac-keybindings.ahk` から作っている。スクリプトを編集したら `make windows-readme` (または `make`) を実行して、このコマンドも更新する。

自動起動をやめるときは、スタートアップフォルダに書き出したスクリプトを消す。

```powershell
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'mac-keybindings.ahk')
```

### 手動で設定する場合

1. AutoHotkey v2 をインストールする。[公式サイト](https://www.autohotkey.com/) からインストーラーをダウンロードするか、`winget install AutoHotkey.AutoHotkey` を実行する。インストールしたくない場合は、公式サイトにあるインストール不要の zip 版を使う。
2. `mac-keybindings.ahk` を Windows にコピーする。
3. `mac-keybindings.ahk` をダブルクリックして実行する。タスクトレイに緑の「H」アイコンが出れば常駐している。
4. Windows の起動時に自動で実行させる場合は、`Win` + `R` で `shell:startup` を開き、`mac-keybindings.ahk` かそのショートカットを置く。

インストール後に開く AutoHotkey Dash はスクリプト作成用のメニューなので、閉じてよい。

### タスクトレイのメニュー

タスクトレイのアイコンを右クリックすると、次の操作ができる。

| メニュー | 用途 |
|---|---|
| Reload Script | スクリプトを書き換えたあとに反映する |
| Suspend Hotkeys | 変換を一時的に止める |
| Exit | 終了する |
