# AutoHotkey

[AutoHotkey](https://www.autohotkey.com/) v2 runs
[`keyboard.ahk`](keyboard.ahk). The script does two jobs that
[Kanata](../kanata/README.md) cannot do: rules for some apps only, and starting
and stopping Kanata. (Windows)

On Windows, the script is at `%USERPROFILE%\.config\autohotkey\keyboard.ahk`.

## Rules

| ID | Rule | Same as on the Mac |
| --- | --- | --- |
| A1 | In WezTerm and VS Code, Esc goes to the app, then English is selected. | Esc in WezTerm, VS Code |
| A2 | In the same apps, Ctrl + [ goes to the app, then English is selected. | Ctrl + [ in WezTerm, VS Code |
| A3 | Kanata runs only while the HHKB is not connected. When the HHKB connects over USB or Bluetooth, the script stops Kanata. When the HHKB goes, the script starts Kanata. | |
| A4 | At sign-in, the script starts Kanata, unless the HHKB is connected. | |
| A5 | There is no notification. Kanata's tray icon shows whether it runs. | |
| A6 | In other apps, Esc and Ctrl + [ do not change the input language. Esc still cancels an IME conversion. | |

When the input language is Japanese or Chinese, Neovim normal-mode keys go to
the IME. A1 and A2 select English in the apps where Neovim runs. See the
[Karabiner-Elements rules](../private_karabiner/README.md) for the same rules
on the Mac.

E1: to select English, the script and Kanata's Left Alt tap send Ctrl + Shift
+ 1. Windows takes this hotkey before an app sees it (step S1).

### Why A3

Kanata's default build changes every keyboard (see
[Why not the Interception driver](../kanata/README.md#why-not-the-interception-driver)).
On the HHKB, its rules break these keys:

- Control (next to A) sends Left Ctrl, so it becomes the layer key.
- Fn + Tab sends Caps Lock, which Kanata changes to Left Ctrl.
- Right Alt sends Left Alt + Left Shift. Kanata can see a tap of Left Alt,
  select English, and not change the input language.

The script finds the HHKB by PFU's vendor ID, `04FE`, in the device ID. It
runs Kanata from `%LOCALAPPDATA%\kanata`, where it puts the exe from the
Chocolatey package's zip (see [Install](../kanata/README.md#install) in the
Kanata README).

## Install

1. Run `chezmoi apply` (from WSL2 on a host that applies from there). It
   copies `keyboard.ahk`, `kanata.kbd` and `setup.ps1` to the Windows home.
2. In an admin PowerShell 7, run `pwsh -File ~/setup.ps1`. It installs
   AutoHotkey and Kanata from the Chocolatey manifest, and makes the two
   [Windows settings](#windows-settings).
3. Sign out and sign in.

## Windows settings

The "Setting up the keyboard" section of
[`setup.ps1`](../../executable_setup.ps1) makes these settings. Each one
takes effect at the next sign-in. A rerun changes nothing that is already
set.

| ID | Setting | To make it by hand |
| --- | --- | --- |
| S1 | Ctrl + Shift + 1 selects English (United States). Without this hotkey, the app gets Ctrl + Shift + 1: Esc in WezTerm types `!`, and Claude Code opens its shell command mode. | Settings → Time & language → Typing → Advanced keyboard settings → Input language hot keys → "Switch to English (United States)". |
| S1b | Ctrl + Shift + 0 selects Japanese. Kanata and this script do not use it. A slot that already uses these keys, such as an old one for the legacy Japanese IME, is changed to select Japanese. | The same place → "Switch to Japanese". |
| S2 | `keyboard_ahk.lnk` in the Startup folder (`shell:startup`) runs `AutoHotkey.exe` with the full path of `keyboard.ahk`. The portable package registers no `.ahk` file type, and Windows does not expand `%USERPROFILE%` in a shortcut's arguments. | Make a shortcut with the target `"C:\ProgramData\chocolatey\lib\autohotkey.portable\tools\AutoHotkey.exe" "C:\Users\<you>\.config\autohotkey\keyboard.ahk"`. |

## Change a rule

1. Edit [`dot_config/autohotkey/keyboard.ahk`](keyboard.ahk).
2. From WSL2, run `chezmoi apply`. It copies the file to the Windows home.
3. Reload the script from its tray icon.

## Limits

- While an admin window is in front, the script changes nothing.
- The HHKB has no tap key that selects English. A1, A2 and its Right Alt still
  work.
- When the script stops Kanata, Kanata's tray icon can stay until the pointer
  moves over it.
