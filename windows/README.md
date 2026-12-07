# windows

Windows 側で動かす設定。

```
windows/
└── autohotkey/
    └── mac-keybindings.ahk   Mac のショートカットを Windows で再現する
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

1. AutoHotkey v2 をインストールする。方法は次のどちらか。
   - [公式サイト](https://www.autohotkey.com/) から v2 のインストーラーをダウンロードして実行する。
   - ターミナルで `winget install AutoHotkey.AutoHotkey` を実行する。

   インストールしたくない場合は、公式サイトにあるインストール不要の zip 版を使う。
2. dotfiles を clone するか、`mac-keybindings.ahk` を Windows にコピーする。
3. `mac-keybindings.ahk` をダブルクリックして実行する。タスクトレイに緑の「H」アイコンが出れば常駐している。
4. Windows の起動時に自動で実行させる場合は、`Win` + `R` で `shell:startup` を開き、`mac-keybindings.ahk` のショートカットを置く。

タスクトレイのアイコンを右クリックすると、次の操作ができる。

| メニュー | 用途 |
|---|---|
| Reload Script | スクリプトを書き換えたあとに反映する |
| Suspend Hotkeys | 変換を一時的に止める |
| Exit | 終了する |
