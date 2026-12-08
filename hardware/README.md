# hardware

キーボード本体に書き込む設定のバックアップ。`.hks` は HHKB のキーマップ変更ツールで読み込んで書き込む。

```
hardware/
├── hhkb-studio/   HHKB Studio (PD-ID100Y)
│   ├── factory.hks   工場出荷時設定のバックアップ
│   └── custom.hks    カスタム設定
└── hhkb-hybrid/   HHKB Professional HYBRID (PD-KB800YNS)
    ├── factory.hks   工場出荷時設定のバックアップ
    └── custom.hks    カスタム設定
```

Windows 側で動かす設定 (AutoHotkey) は [`windows/`](../windows/) にあり、セットアップ手順はリポジトリ直下の [README](../README.md#installation-windows) にある。

# HHKB Studio チートシート

キー名は US 配列マニュアルの表記に合わせている (`Control` は A の左、`Delete` は Tab 段の右端)。

## プロファイル

| 番号 | 用途 |
|---|---|
| 1 | Mac と Windows で共通 (Windows 用の出荷設定をベースにカスタム。Windows では Scancode Map と [`mac-keybindings.ahk`](../windows/autohotkey/mac-keybindings.ahk) を併用) |
| 2 | macOS 用の出荷設定のまま |
| 3 | Windows 用の出荷設定のまま |
| 4 | Windows 用の出荷設定のまま |

| 操作 | キー |
|---|---|
| 切り替え | `Fn` + `C` → `1`〜`4` |
| 使用中のプロファイルと接続先を確認 | `Fn` + `V` |
| 切り替えをやめる | `Fn` + `X` |

- `Fn` + `C` を押すと、今のプロファイル番号の位置の LED が白く点滅する。数字キーを押すと切り替え先の位置が白く点灯し、完了すると消える。
- `Fn` + `V` を押すと LED が「4つ白 → プロファイル番号の位置が白 → 接続先が青」の順に1回ずつ光る。接続先が USB のときは4つとも青。
- 電源を入れると、前回使っていたプロファイルが自動で適用される。

## Bluetooth

数字キー `1`〜`4` に最大4台まで登録できる。

| 操作 | キー |
|---|---|
| 初回ペアリング | `Fn` + `Q` |
| 2台目以降のペアリング | `Fn` + `Q` → `Fn` + `Control` + `1`〜`4` |
| 登録済みの機器に切り替え | `Fn` + `Control` + `1`〜`4` |
| USB 接続に切り替え | USB ケーブルを挿してから `Fn` + `Control` + `0` |
| 1台分の登録を削除 | `Fn` + `Q` → `Fn` + `Control` + `Delete` + `1`〜`4` |
| 全台の登録を削除 | `Fn` + `Q` → `Fn` + `Z` + `Delete` |
| ペアリング待機/ペアリングモードをやめる | `Fn` + `X` |

### ペアリングの流れ

1. 背面の電源スイッチを外側にスライドして電源を入れる (緑が見える状態)。
2. `Fn` + `Q` でペアリング待機モードにする。LED 全体が青く左右に流れる。
3. 初回はそのまま待つ。2台目以降は `Fn` + `Control` + 数字キーで登録先を選ぶ。選んだ番号の位置の LED が青く速く点滅したらペアリングモード。
4. 接続する機器の Bluetooth 設定で `HHKB-Studio<番号>` を選び、表示された数字を入力する。
5. 接続が完了すると LED が消える。

- 登録済みの番号を選ぶと、古い登録は上書きされて消える。
- USB ケーブルを挿すだけでは USB 接続に切り替わらない。

### 省電力と電池

- 電池駆動のとき、30分キー入力がないと省電力モードに入る (ペアリングモード中は10分)。
- 復帰は `Return`。USB 給電中か DIP スイッチ SW6 が ON のときは、どのキーでも復帰する。
- 左端の LED が 30秒おきに橙で1回点滅したら電池残量が少ない。15秒おきに2回点滅したら電池交換。

## ポインティングスティックとジェスチャーパッド

マウスキーの中央ボタン (`Fn2`) を押しながら操作する。

| 操作 | キー |
|---|---|
| カーソル速度 (4段階) | 中央ボタン + `1` (遅い) 〜 `4` (速い) |
| カーソル速度の微調整 (28段階) | 中央ボタン + `B` (遅く) / `G` (速く) |
| ジェスチャーパッドの感度 | 中央ボタン + `6` (低) / `7` (中) / `8` (高) / `9` (最高) |

- カーソル速度の初期値は速度1。4段階で大まかに決めてから `B` / `G` で微調整する。
- 微調整で最小か最大に達すると、LED が白く2回点滅する。
- ジェスチャーパッド感度の初期値は「中」。

## このキーマップでの設計 (`Profile1`)

- **Space の左は `Fn3`**: `H/J/K/L` 移動や `Z` `X` `C` `V` のショートカット (`Cmd+Z/X/C/V`) を `WithFn3` にまとめている。`Fn1` のシステム予約と分離しているため、Space の左 + `C` でプロファイル切り替えモードを誤爆しない。
- **右 Shift の右隣は `Fn1`**: Bluetooth 切り替え (`Fn` + `Control` + `1`〜`4`) やプロファイル切り替え (`Fn` + `C`) などのシステム操作に使う。`WithFn1` の `Z` `X` `C` `V` は未割り当てに戻している。
- **最下段一番右は `Right Option`**: Mac での Aqua Voice 起動キー専用 (`Left Ctrl` や `Right Cmd`、MacBook 内蔵キーボードと競合しない)。

## Windows で使うとき

1. キーマップ変更ツールで `hhkb-studio/custom.hks` を書き込む。キーマップはキーボード本体に保存されるので、Mac から書き込んでおけば Windows にツールを入れる必要はない。
2. Windows でも Profile1 をそのまま使う。Mac と同じプロファイルなので、接続先を切り替えてもプロファイルを切り替える必要はない。
3. Windows の「言語のオプション」で、ハードウェアキーボードを「英語キーボード (101/102 キー)」にする。
4. Scancode Map で右 Win を右 Ctrl に置き換え、AutoHotkey で `mac-keybindings.ahk` を常駐させる。手順はリポジトリ直下の [README の Installation (Windows)](../README.md#installation-windows) を参照。

Profile1 のキーは Windows に次のように届き、Windows 側で Mac と同じ動きに変換する。

| キー | Windows に届くキー | 変換 |
|---|---|---|
| 右◇ (`Right Cmd`) | 右 Win | Scancode Map で右 Ctrl にする。OS レベルの置き換えなので、Cmd+L などで画面ロック (Win+L) にならない |
| `Fn3` + `Z/X/C/V` | 左 Win + `Z/X/C/V` | AHK で `Ctrl+Z/X/C/V` にする |
| `Fn3` + 最下段左 + `H/L` | Alt + ←/→ | AHK で `Ctrl+←/→` (単語移動) にする |

Fn + `Right Option` は Mac に合わせて `Right Option` のままなので、Windows ではキーボードから Win キーを押せない。Windows 検索は Cmd+Space で開ける。

## 参考

- [ペアリングおよび動作切り替え時のキー操作](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/use_fnkeys_ope.html)
- [Bluetooth 接続する](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/connect_bluetooth.html)
- [機器の接続を切り替える](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/connect_device_switch.html)
- [LED インジケーターの状態](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/led_status.html)
- [プロファイル](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/profile.html)
- [ポインティングスティックの速度](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/set_pointingstick_speed.html)
