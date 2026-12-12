# Kanata

[Kanata](https://github.com/jtroo/kanata) changes key events before Windows
gets them. This config gives the laptop keyboard (MSI Vector GP66) the
[Karabiner-Elements rules](../private_karabiner/README.md) of the MacBook. Those
rules copy the keys of the
[HHKB Studio keymap](../../keyboards/hhkb_studio/README.md). (Windows)

[`kanata.kbd`](kanata.kbd) is the config. On Windows, Kanata reads it from
`%USERPROFILE%\.config\kanata\kanata.kbd`.

Kanata runs only while the HHKB is not connected.
[AutoHotkey](../autohotkey/README.md) starts and stops it. Do not make a
Startup shortcut for Kanata.

## Rules

The laptop keyboard has no Fn key that Windows can see. The Ctrl key at the
bottom-left corner does the work of the Mac's fn key.

| ID | Key | Tap | Hold | Same as on the Mac |
| --- | --- | --- | --- | --- |
| K1 | Caps Lock | Left Ctrl | Left Ctrl | Caps Lock to Control |
| K2 | Corner Ctrl | Nothing | Ctrl, and the layer below | fn |
| K3 | Left Alt | Selects English (Ctrl + Shift + 1) | Left Alt | Left Cmd, tap |
| K4 | Right Alt | Win + Tab (Task View) | Right Alt | Right Cmd, tap |
| K5 | Right Ctrl | Left Alt + Shift (next input language) | Right Ctrl | Right Option, tap |

While you hold the corner Ctrl:

| ID | Keys | Sends | Same as on the Mac |
| --- | --- | --- | --- |
| L1 | H, J, K, L | Left, Down, Up, Right | fn + H, J, K, L |
| L2 | A, D | Ctrl + Left, Right (one word) | fn + A, D |
| L3 | Q, E | Home, End (line start, line end) | fn + Q, E |
| L4 | Tab | Caps Lock | fn + Tab |
| L5 | Any other key | Ctrl and the key | |
| L6 | Shift, Alt, Win | Go through, so Shift + H selects to the left | Other modifiers go through |

A tap is a press and release in less than 300 ms with no other key. If you
press another key while you hold K3, K4 or K5, the modifier goes down at that
moment. A lone tap thus sends nothing else, and Left Alt does not open the menu
bar of an app. The time is `hold-ms` in `kanata.kbd`.

K3 needs a Windows input language hotkey: Ctrl + Shift + 1 for English
(United States). `setup.ps1` sets it (see
[step S1](../autohotkey/README.md#windows-settings)).

## Why not the Interception driver

With the Interception driver, Kanata can change only the laptop keyboard and
leave the HHKB alone. The free driver works for the first 10 keyboards that
connect after a restart, and each Bluetooth reconnect counts as a new keyboard.
After that, a keyboard that connects sends no keys until the next restart
([oblitum/Interception#25](https://github.com/oblitum/Interception/issues/25)).

This config uses the default build, which has no driver. It changes every
keyboard, so AutoHotkey stops it while the HHKB is connected.

## Install

Do the steps in [`../autohotkey/README.md`](../autohotkey/README.md#install).
`setup.ps1` installs Kanata from the Chocolatey manifest
([`install.ps1`](../powershell/chocolatey/install.ps1)), and AutoHotkey starts
it.

The Chocolatey package copies the release zips and extracts nothing, so
`kanata` is not on `PATH`. `keyboard.ahk` takes the tray build,
`kanata_windows_gui_winIOv2_x64.exe`, out of `windows-binaries-x64.zip` into
`%LOCALAPPDATA%\kanata`. After `choco upgrade kanata`, it takes the new exe out
the next time that Kanata starts.

## Change a rule

1. Edit [`dot_config/kanata/kanata.kbd`](kanata.kbd).
2. From WSL2, run `chezmoi apply`. It copies the file to the Windows home.
3. Check the config in PowerShell with the console build from the zip:

   ```powershell
   C:\Windows\System32\tar.exe -xf "$env:ChocolateyInstall\lib\kanata\tools\windows-binaries-x64.zip" -C $env:TEMP kanata_windows_tty_winIOv2_x64.exe
   & "$env:TEMP\kanata_windows_tty_winIOv2_x64.exe" --check --cfg "$env:USERPROFILE\.config\kanata\kanata.kbd"
   ```

4. Reload the config from Kanata's tray icon.

If you change a key in the HHKB Windows keymap
([`keyboards/hhkb_studio/`](../../keyboards/hhkb_studio/README.md)), change the
rule here too.

## Limits

- While an admin window is in front (an admin terminal, Task Manager), Kanata
  changes no keys. Caps Lock is Caps Lock there.
- While the HHKB is connected, the laptop keyboard has no rules.
- Alt + click within 300 ms of pressing Left Alt has no Alt. The same applies
  to Right Alt and Right Ctrl.
- If you exit Kanata from its tray icon, AutoHotkey starts it again at the next
  device change.
- Kanata shows no error notifications (`notify-error no`). PowerToys and
  AutoHotkey release modifiers that Kanata holds, for example the Alt of
  Alt + T in Firefox. Kanata reports each one as "Unexpected keycode is pressed
  in kanata but not in Windows", and the keys still work. A config error is
  hidden too, so run the check in [Change a rule](#change-a-rule) before you
  reload. To read Kanata's log, run
  [DebugView](https://learn.microsoft.com/sysinternals/downloads/debugview).

To stop Kanata when the keys do not work, hold Left Ctrl, Space and Esc
together. Kanata reads these three keys before it changes them.
