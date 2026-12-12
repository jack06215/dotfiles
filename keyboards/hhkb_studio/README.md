# HHKB Studio keymaps (repo only)

These files are exports from HHKB Keymap Tool for the HHKB Studio keyboard.
chezmoi does not install them, because no program reads them from `$HOME`.
You import them into the keyboard by hand.

| File | Keymap for |
| --- | --- |
| [`hhkb_studio_settings_macos.hks`](hhkb_studio_settings_macos.hks) | macOS |
| [`hhkb_studio_settings_windows.hks`](hhkb_studio_settings_windows.hks) | Windows |
| [`hhkb_studio_settings_termux_dex.hks`](hhkb_studio_settings_termux_dex.hks) | Termux in Samsung DeX |

The files are JSON. Only the `Keymap` object is different between them. The DIP
switches, the pointing stick and the gesture pad settings are the same.

On macOS, Karabiner-Elements gives the built-in MacBook keyboard some keys of
the macOS keymap. See [`dot_config/private_karabiner/`](../../dot_config/private_karabiner/README.md).
If you change those keys here, change the Karabiner-Elements rules too.

On Windows, Kanata gives the laptop keyboard the same keys of the Windows
keymap. See [`dot_config/kanata/`](../../dot_config/kanata/README.md). If you
change those keys here, change the Kanata rules too.

## The Samsung DeX keymap

The DeX keymap is a copy of the Windows keymap with some changes, because DeX
uses Windows shortcuts. The key that is Left Cmd on macOS works as Ctrl (see
[Left Cmd](#left-cmd)). Android keeps the Win (Meta) key for its own shortcuts,
and Termux reads only Ctrl, Alt and Shift.

| Keys | Sends | Does |
| --- | --- | --- |
| Fn + Backspace | Delete | Deletes forward |
| Fn2 + Backspace | Win + Backspace | DeX Back |
| Fn2 + Enter | Win + Enter | DeX Home |
| Fn2 + N | Win + N | DeX notifications |
| Fn2 + V | Ctrl + Alt + V | Termux paste |
| Fn + G | Shift + Win + S | Screenshot of an area. Print Screen does not take a screenshot in DeX. |
| Right Alt, Fn2 + / | Left Alt + Right Shift | Changes the input language |
| Left Cmd + Space | Win + F | Opens Finder (the DeX search) |

DeX changes the language only when Shift goes down while Alt is held. With
Right Shift, Alt always goes down first. Left Shift + Left Alt sends Shift
first, and DeX does not change the language.

### Left Cmd

Left Cmd is the Fn3 key. It is not a Ctrl key. In the Fn3 layer, each key
sends Ctrl and the key, so Left Cmd + C sends Ctrl + C. Space sends Win + F,
which opens Finder. The keyboard cannot change only Ctrl + Space, because Ctrl
does not change the layer.

Left Cmd sends Ctrl only with the keys of the Fn3 layer. For these, use the
Control key (next to A):

- Ctrl + click and Ctrl + scroll
- Ctrl with an Fn or Fn2 key, for example Ctrl + arrows
- Ctrl + Space, which nvim uses as `<C-Space>`

The keymap needs these settings on the phone:

- Physical keyboard, language switch shortcut: **Left Alt + Shift**. Do not use
  Ctrl + Space. DeX would take it before Termux gets it, and nvim uses
  `<C-Space>`.
- Samsung DeX, **Cmd + arrows to move windows**: on. Fn + F and Fn + ' use it.

Write the keymap to profile 3. On the keyboard, press Fn + C, then 3.

## Change a keymap

1. Open the `.hks` file for the OS in HHKB Keymap Tool.
2. Change the keymap and write it to the keyboard.
3. Export the keymap over the same file, then commit it.
