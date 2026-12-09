# Karabiner-Elements

[Karabiner-Elements](https://karabiner-elements.pqrs.org/) changes key events
before macOS gets them. This config gives the MacBook keyboard the keys of the
[HHKB Studio keymap](../../keyboards/hhkb_studio/README.md). It also adds keys
that select English for Neovim. (macOS)

[`karabiner.json`](karabiner.json) is the config. `chezmoi apply` writes it to
`~/.config/karabiner/karabiner.json`, and Karabiner-Elements loads it again
when the file changes.

## Rules

On the built-in keyboard only:

| Keys | Sends | Same as on the HHKB |
| --- | --- | --- |
| Caps Lock | Control | Control, next to A |
| fn + Tab | Caps Lock | Fn + Tab |
| Right Cmd, tap | Ctrl + Up (Mission Control) | Right Cmd |
| Right Option, tap | Ctrl + Option + Space (next input source) | Right Alt |
| fn + H, J, K, L | Left, Down, Up, Right | Fn2 + H, J, K, L |
| fn + A, D | Option + Left, Right (one word) | Fn2 + A, D |
| fn + Q, E | Cmd + Left, Right (line start, line end) | Fn2 + Q, E |

The fn rules replace two macOS shortcuts: fn + Q (Quick Note) and fn + E
(Character Viewer). Other modifiers that you hold go through, so fn + Shift + H
selects to the left.

On all keyboards:

| Keys | Sends | Where |
| --- | --- | --- |
| Left Cmd, tap | Selects Australian | All apps |
| Esc, Ctrl + [ | The key, then selects Australian | WezTerm, VS Code |

When the input source is Japanese or Zhuyin, Neovim normal-mode keys go to the
input method. Esc thus also selects English in the apps where Neovim runs. In
other apps, Esc only cancels a conversion. To type Japanese in Neovim, use
skkeleton (see [`dot_config/nvim/lua/plugins/skkeleton/`](../nvim/lua/plugins/skkeleton/README.md)).

A tap is a press and release in less than 300 ms with no other key. If you hold
the key with another key, it is a usual modifier. The time is
`basic.to_if_alone_timeout_milliseconds` in `karabiner.json`.

## Install

1. Install the app: `brew install --cask karabiner-elements`. The macOS
   [`Brewfile`](../../brewfiles/darwin) also installs it.
2. Open Karabiner-Elements. Do the steps that it shows. It asks you to allow
   its driver extension, background items and Accessibility in System
   Settings.
3. Run `chezmoi apply`.

## Change a rule

1. Edit [`dot_config/private_karabiner/karabiner.json`](karabiner.json).
2. Run `chezmoi apply`.

> [!IMPORTANT]
> Karabiner-Elements writes `karabiner.json` when you change a setting in its
> window. The next `chezmoi apply` deletes that change. After a change in the
> window, run `chezmoi re-add ~/.config/karabiner/karabiner.json`.
