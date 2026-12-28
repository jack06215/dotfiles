# tmux

chezmoi installs this folder as `~/.config/tmux`. If you are new to tmux, read
[`TUTORIAL.md`](TUTORIAL.md) first. This config is not stock tmux, so a generic
tmux tutorial teaches keys that do not work here.

## Keys to know

The prefix is `Ctrl-S`. Press it and release it, then press the next key. Most
daily actions do not use the prefix: they are on `Alt` keys.

| Keys | Action |
| --- | --- |
| `prefix`, then `Space` | Open a menu of all actions (tmux-which-key). |
| `prefix`, then `?` | List the key bindings that have a note. |
| `prefix`, then `r` | Load the config again. |
| `prefix`, then `I` | Install the plugins. |
| `prefix`, then `y` | Start Claude Code, Copilot CLI or agy (Antigravity CLI) in a popup for the current directory. |
| `prefix`, then `u` | Select one of the running agents. |
| `Alt-S` | Switch to another session. |
| `Alt-P` | Paste from the system clipboard. |

These actions are only in the menu, so press `prefix` and `Space` before the
keys:

| Keys | Action |
| --- | --- |
| `o` | Pick a git repository and open [the coding layout](#the-coding-layout) there, or go to the layout that is open for it. |
| `g`, then `g` | Open lazygit in the current directory. |
| `g`, then `b` | Switch to a local or remote branch, then pull it. |
| `g`, then `c` | Fetch, then pick which branches to delete from those that are gone on the remote. |
| `d`, then `a` | Run `chezmoi apply`, then load the tmux config again. |
| `d`, then `d` | Show what `chezmoi apply` would change. |
| `f`, then `r` | Pick a `claude_factory` plan and read the report of its latest run. |

## The coding layout

At start, the tmux tab of WezTerm has one shell. To open the coding layout, run
`work`. It asks for a window name, then opens a new tmux window with three
panes:

```text
+-------------------------------+
|            editor             |
+---------------+---------------+
|     logs      |     shell     |
+---------------+---------------+
```

- `editor` and `shell` start in the current directory.
- `logs` starts at the root of the git repository. Outside a repository, it
  starts in the current directory.

If you press Enter with no name, the window gets the name of the current
directory. `Esc` cancels. `work <name>` does not ask. Outside tmux, `work`
opens the layout as a tmux session with that name.

## Files

| File | Purpose |
| --- | --- |
| [`tmux.conf`](tmux.conf) | The config. |
| [`TUTORIAL.md`](TUTORIAL.md) | A guide to this config for a tmux beginner, with a full key reference. |
| [`which-key.yaml`](which-key.yaml) | The menu for `prefix`, then `Space`. The plugin reads its config only from its own folder, so `tmux.conf` links this file there. After an edit, press `prefix`, then `r`. The file header gives two quoting rules. If you break one, the menu fails without an error. |
| [`executable_main-session.sh`](executable_main-session.sh) | Makes or attaches the session `main`, which starts with one shell. The first WezTerm tab runs it. |
| [`executable_dev-workspace.sh`](executable_dev-workspace.sh) | Makes [the coding layout](#the-coding-layout). `work`, from [`dot_config/zsh/src/tmux.zsh`](../zsh/src/tmux.zsh), runs it with `--window`. Without `--window`, the layout gets its own session, and `-r` deletes that session and makes it again. |
| [`agent-hatch/`](agent-hatch/) | The plugin behind `prefix`, then `y` and `u`. It is a fork of craftzdog/tmux-claude-hatch (MIT). Each agent's hooks write the agent status on its pane, so one picker covers all agents. |

## Plugins

chezmoi installs TPM, the tmux plugin manager, from
[`.chezmoiexternal.toml`](../../.chezmoiexternal.toml) into
`~/.local/share/tmux/plugins/tpm` (not on Windows). `tmux.conf` sets
`TMUX_PLUGIN_MANAGER_PATH` to that folder. `~/setup.sh` installs the plugins,
or you can press `prefix`, then `I`. Thus you do not need Step 1 of
`TUTORIAL.md`, which clones TPM by hand.

The status bar content comes from
[`dot_config/tmux-powerline/`](../tmux-powerline/).

## Alt keys and other programs

`tmux.conf` puts many bindings on `Alt` plus a letter or a digit, without the
prefix. Other programs must not take those keys:

- GlazeWM does not bind them. See
  [`dot_glzr/README.md`](../../dot_glzr/README.md).
- WezTerm binds its own keys to `Cmd` on macOS and to `Ctrl-Shift` on other
  platforms. On macOS, it also makes both Option keys send `Alt`, so they do
  not type special characters.
