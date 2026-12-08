#Requires AutoHotkey v2.0
#SingleInstance Force

; HHKB Studio の Profile1 (hardware/hhkb-studio/custom.hks) を Windows でもそのまま使い、Mac と同じ操作感にする。
; 使い方はリポジトリ直下の README.md の「Installation (Windows)」を参照。
; 前提: 右◇ (Profile1 では右Win) を Scancode Map で右Ctrl に置き換えている (Mac の Command 役)。A の左 = 左Ctrl (Mac の Control 役)。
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

; --- Option + 矢印 (Fn3+最下段左+H/L) ---
; 代わりに Alt+←/→ (ブラウザの戻る/進む) は使えなくなる。Mac でも Option+←/→ は単語移動なので操作感は同じ。
!Left::Send "^{Left}"
!Right::Send "^{Right}"
!+Left::Send "^+{Left}"
!+Right::Send "^+{Right}"

; --- Command + Z/X/C/V (Fn3+Z/X/C/V) ---
; Profile1 の Fn3 レイヤーは左Win (Mac の Command) 付きで送るので、Ctrl に置き換える。
; 左Win は Scancode Map で置き換えない (ノート PC の内蔵キーボードの Win キーまで変わってしまうため)。
<#z::Send "^z"
<#x::Send "^x"
<#c::Send "^c"
<#v::Send "^v"

; --- 削除 ---
>^Backspace::Send "+{Home}{Backspace}"  ; Command+Delete で行頭まで削除
!Backspace::Send "^{Backspace}"         ; Option+Delete で単語削除 (Windows の Alt+BS は「元に戻す」になるため)

; --- アプリ操作 ---
RCtrl & Tab::AltTab                     ; Command+Tab でアプリ切り替え
>^q::Send "!{F4}"                       ; Command+Q で終了
>^Space::Send "#s"                      ; Command+Space (Spotlight) で Windows 検索
>^+4::Send "#+s"                        ; Command+Shift+4 で範囲スクリーンショット

; --- 入力切り替え ---
<^Space::ToggleIME()                    ; Control+Space で IME オン/オフ

; 入力中のウィンドウの IME を直接オン/オフする。キーを送らないので、キーボード配列の設定に左右されない。
ToggleIME() {
    hwnd := WinExist("A")
    ; 実際に入力を受け取っているコントロールを使う (GUITHREADINFO の hwndFocus)
    info := Buffer(8 + A_PtrSize * 6 + 16, 0)
    NumPut("UInt", info.Size, info)
    if DllCall("GetGUIThreadInfo", "UInt", 0, "Ptr", info) {
        if focus := NumGet(info, 8 + A_PtrSize, "Ptr")
            hwnd := focus
    }
    imeWnd := DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", hwnd, "Ptr")
    if !imeWnd
        return
    DetectHiddenWindows true
    ; WM_IME_CONTROL (0x283) で IMC_GETOPENSTATUS (0x5) を読み、反対の値を IMC_SETOPENSTATUS (0x6) で設定する
    try {
        isOpen := SendMessage(0x283, 0x5, 0, , imeWnd)
        SendMessage(0x283, 0x6, !isOpen, , imeWnd)
    }
}
