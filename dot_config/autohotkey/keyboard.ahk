; Keyboard rules that Kanata cannot do. README.md lists them by ID (A1 to A6, E1).
#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent

; ---- A1, A2: Esc and Ctrl + [ also select English where Neovim runs ----

GroupAdd "nvimHosts", "ahk_exe wezterm-gui.exe"
GroupAdd "nvimHosts", "ahk_exe Code.exe"

; E1: the Windows input language hotkey for English (United States). It is set
; by hand (README.md, S1). Kanata's Left Alt tap sends the same keys.
SelectEnglish() {
    Send "^+1"
}

#HotIf WinActive("ahk_group nvimHosts")
~Esc::SelectEnglish()
~^[::SelectEnglish()
#HotIf

; ---- A3, A4: Kanata runs only while the HHKB is not connected ----
; Without the Interception driver, Kanata changes every keyboard. On the HHKB
; that breaks its own Control, Fn + Tab and Right Alt keys.

; The tray build without the Interception driver. Not the cmd_allowed build,
; which can run commands from a config.
kanataName := "kanata_windows_gui_winIOv2_x64.exe"
kanataZip := (EnvGet("ChocolateyInstall") || "C:\ProgramData\chocolatey")
    . "\lib\kanata\tools\windows-binaries-x64.zip"
kanataBinDir := EnvGet("LOCALAPPDATA") "\kanata"
kanataExe := kanataBinDir "\" kanataName
kanataDir := EnvGet("USERPROFILE") "\.config\kanata"
kanataCfg := kanataDir "\kanata.kbd"

; The Chocolatey package copies the release zips and extracts nothing. Take the
; exe out of the zip, and again when choco upgrade replaces the zip.
ExtractKanata() {
    if !FileExist(kanataZip)
        return
    stamp := FileGetTime(kanataZip) " " FileGetSize(kanataZip)
    stampFile := kanataBinDir "\zip-stamp.txt"
    if FileExist(kanataExe) && FileExist(stampFile) && FileRead(stampFile) = stamp
        return
    ; Windows locks the exe while Kanata runs. Keep the old exe until Kanata stops.
    if ProcessExist(kanataName)
        return
    DirCreate kanataBinDir
    ; Windows' own tar reads zip files. A tar from Git for Windows does not.
    tar := A_WinDir "\System32\tar.exe"
    cmd := Format('"{1}" -xf "{2}" -C "{3}" {4}', tar, kanataZip, kanataBinDir, kanataName)
    if RunWait(cmd, , "Hide") = 0 {
        try FileDelete stampFile
        FileAppend stamp, stampFile
    }
}

HhkbConnected() {
    ; 04FE is PFU's USB vendor ID. It is in the device ID over USB and Bluetooth.
    query := "SELECT DeviceID FROM Win32_PnPEntity"
        . " WHERE PNPClass = 'Keyboard' AND DeviceID LIKE '%04FE%'"
    for _ in ComObjGet("winmgmts:").ExecQuery(query)
        return true
    return false
}

Sync() {
    if HhkbConnected() {
        if ProcessExist(kanataName)
            ProcessClose kanataName
    } else if !ProcessExist(kanataName) {
        ExtractKanata()
        if FileExist(kanataExe)
            Run Format('"{1}" --cfg "{2}"', kanataExe, kanataCfg), kanataDir
    }
}

ExtractKanata()
if !FileExist(kanataExe) {
    TrayTip "No " kanataZip ". Run choco install kanata, then reload this script.", "keyboard.ahk"
} else {
    ; WM_DEVICECHANGE comes several times for one connect, so wait 1 s and sync once.
    OnMessage 0x0219, (*) => SetTimer(Sync, -1000)
    Sync()
}
