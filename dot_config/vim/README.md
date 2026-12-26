# vim config

A vim setup that runs *next to* nvim rather than replacing it — small enough to
open instantly for a commit message, capable enough to actually work in when
nvim is overkill or unavailable.

nvim is still the IDE. vim is what `$EDITOR` points at, so it takes the
short-lived edits — commit messages, rebase conflicts, `sudoedit`, opening a
file out of an fzf picker — plus real editing when that's what's in front of
you.

Plugins are managed with [vim-plug](https://github.com/junegunn/vim-plug).

## Files

| Path | Purpose |
| --- | --- |
| `vimrc` | The whole config. |
| `autoload/plug.vim` | vim-plug itself, vendored and tracked in git. |
| `after/ftplugin/gitcommit.vim` | Commit-message tuning, layered on vim's bundled `gitcommit` ftplugin. |
| `autoload/commitmsg.vim` | The logic of the commit buffer: the cancel on quit, the last commit text and the <kbd>Tab</kbd> completion. vim reads it only for a commit message. |
| `autoload/vimai.vim` | The logic of the AI keys: what may go to Claude, the job that asks it, and what happens with the answer. vim reads it only when you press an AI key. |

Plugins install to `$XDG_DATA_HOME/vim/plugged`, which is **not** under
`runtimepath` — vim-plug manages rtp itself and overlapping the two breaks it.
Language servers install to `$XDG_DATA_HOME/vim-lsp-settings/servers`.

## How it loads

vim ≥ 9.1.0327 looks for `$XDG_CONFIG_HOME/vim/vimrc` on its own, so there is
no `~/.vimrc` and no symlink step. To confirm the running vim supports it:

```sh
vim --version | grep XDG_CONFIG_HOME
#   3rd user vimrc file: "$XDG_CONFIG_HOME/vim/vimrc"
```

Picking up the XDG vimrc also makes vim set `$MYVIMDIR` and put it at the head
of `'runtimepath'`, with `$MYVIMDIR/after` at the tail. That's how
`autoload/plug.vim` and `after/ftplugin/` are found with no rtp fiddling, and
it drops `~/.vim` out of the path entirely.

`plug.vim` is committed to this repo rather than fetched at startup, so a fresh
machine needs no network and no bootstrap logic. Plugins themselves still need
one command on a new machine:

```sh
chezmoi apply
vim -c 'PlugInstall --sync' -c 'qa'
```

## Ordering rules

The layout of `vimrc` is load-bearing. The first two are marked `ORDER:` in
the file.

**1. `mapleader` must be set before `plug#end()`.** Plugins resolve `<leader>`
at definition time, so a leader set afterwards binds their mappings to the
wrong key.

**2. The chezmoi filetype block must be registered before `plug#end()`.**
`plug#end()` calls `filetype plugin indent on` (plug.vim:399). Autocmds fire in
registration order, and vim's own rule types every `*.tmpl` as `template`,
after which `did_filetype()` makes any re-detect a silent no-op. Move that
block below `plug#end()` and chezmoi template detection breaks **with no
error message**.

**3. Plugin mappings cannot be guarded with `exists()`.** Vim sources plugin
files only *after* the vimrc finishes, so `if exists(':Files')` around a
mapping is always false and silently skips it. The same trap applies to
`exists('*some#autoload#func')`, which stays false until something first calls
into that autoload file. Define plugin mappings unconditionally — the failure
mode without the plugin is `E492` on keypress, which says exactly what's
wrong.

## Plugins

| Plugin | Why |
| --- | --- |
| `tpope/vim-surround` | `ys`/`cs`/`ds`. Same plugin you use in nvim. |
| `tpope/vim-repeat` | Makes `.` repeat surround and sneak. Both plugins expect it. |
| `tpope/vim-commentary` | `gc`. The vim equivalent of Comment.nvim. |
| `justinmk/vim-sneak` | `s{char}{char}` two-character jump. The nearest vim equivalent to flash.nvim. |
| `andymass/vim-matchup` | `%` across keywords, not just brackets. Same plugin as nvim, same settings. |
| `editorconfig/editorconfig-vim` | Honours `.editorconfig`. Not built into vim 9.1, unlike newer builds. |
| `junegunn/fzf` + `fzf.vim` | `:Files`/`:Rg`/`:GFiles`/`:History`. |
| `tpope/vim-fugitive` | In-buffer git — blame, diff, staging while editing. |
| `junegunn/goyo.vim` | Writing mode. Same plugin and dimensions as nvim. |
| `liuchengxu/vim-which-key` | The menu of the leader keys, on <kbd>Space</kbd> alone. The vim equivalent to which-key.nvim. |
| `prabirshrestha/vim-lsp` + `asyncomplete` + `asyncomplete-lsp` + `mattn/vim-lsp-settings` | LSP and completion in pure vimscript over `+job`/`+channel`. |

Deliberately **not** included: a colorscheme plugin (vim ships `retrobox`, a
gruvbox port, so the nvim theme matches at zero cost), git gutter signs, and
hardtime.

The fzf **binary** comes from brew, so the vimrc adds
`/opt/homebrew/opt/fzf` to the runtimepath as a local `Plug` rather than
cloning a second copy of the repo. It falls back to Linuxbrew's path, then to
cloning `junegunn/fzf` with `fzf#install()`.

### Managing them

| Command | Action |
| --- | --- |
| `:PlugInstall` | Install anything missing. |
| `:PlugUpdate` | Update all plugins. |
| `:PlugDiff` | Review what changed since last update; `X` on a commit rolls it back. |
| `:PlugClean` | Remove plugins no longer listed in the vimrc. |
| `:PlugStatus` | Health check. |
| `:PlugUpgrade` | Update vim-plug itself — then commit the `autoload/plug.vim` diff. |

## Keybindings

Leader is <kbd>Space</kbd>. Where nvim has the same action, the key matches
nvim, so muscle memory carries over in both directions.

<kbd>Space</kbd> alone opens a menu of the leader keys after half a second
(`timeoutlen`), in normal and in visual mode. A key that you type faster runs
with no menu. The menu shows only the keys that work in this buffer and in this
mode, so <kbd>Space</kbd> <kbd>c</kbd> is there only with a language server. In
the menu, <kbd>Backspace</kbd> goes back from a group, and <kbd>Esc</kbd> closes
it.

A new leader key needs a name in the table `g:vimrc_leader_names` of the
`vimrc`. Without a name, it works, but the menu does not show it, and
`zsh tools/vim-test/run.zsh menu` fails.

### Files and search

| Key | Action |
| --- | --- |
| <kbd>Space</kbd> <kbd>f</kbd><kbd>f</kbd> | `:Files` — all files (via `fd`). |
| <kbd>Space</kbd> <kbd>f</kbd><kbd>g</kbd> | `:Rg` — ripgrep across the project. |
| <kbd>Space</kbd> <kbd>f</kbd><kbd>b</kbd> | `:Buffers` |
| <kbd>Space</kbd> <kbd>F</kbd> | `:GFiles` — git-tracked only. |
| <kbd>Space</kbd> <kbd>/</kbd> | `:Rg` — same as <kbd>Space</kbd> <kbd>f</kbd><kbd>g</kbd>. |
| <kbd>Space</kbd> <kbd>s</kbd><kbd>b</kbd> | `:BLines` — search within the current buffer. |
| <kbd>Space</kbd> <kbd>:</kbd> | `:History:` — command history. |

`ff`/`fg`/`fb` are the keys telescope has in the nvim config, and `/` and `sb`
are LazyVim's grep and buffer-lines keys. Nothing is bound
to a bare <kbd>Space</kbd> <kbd>f</kbd>: vim would wait out `timeoutlen` before
running it, and an nvim-habit <kbd>Space</kbd> <kbd>f</kbd><kbd>g</kbd> would
open `:Files` with a `g` already typed into the prompt.

Inside a picker: <kbd>Ctrl</kbd>+<kbd>t</kbd> tab, <kbd>Ctrl</kbd>+<kbd>x</kbd>
split, <kbd>Ctrl</kbd>+<kbd>v</kbd> vsplit, <kbd>Ctrl</kbd>+<kbd>/</kbd> toggles
the preview.

### Windows, buffers and quickfix

LazyVim's keys. vim has none of these built in, and they come up here:
`git edit-unmerged` opens a buffer per conflicted file, `:grep` (ripgrep) fills
the quickfix list, and `:Gdiffsplit` opens windows.

| Key | Action |
| --- | --- |
| <kbd>Ctrl</kbd>+<kbd>h</kbd>/<kbd>j</kbd>/<kbd>k</kbd>/<kbd>l</kbd> | Move to the window left/below/above/right. |
| <kbd>[</kbd><kbd>b</kbd> / <kbd>]</kbd><kbd>b</kbd> | Previous/next buffer. Takes a count. |
| <kbd>H</kbd> / <kbd>L</kbd> | Previous/next buffer, as above. Replaces vim's jump to the top/bottom of the screen, as LazyVim does. |
| <kbd>[</kbd><kbd>q</kbd> / <kbd>]</kbd><kbd>q</kbd> | Previous/next quickfix entry. Takes a count. |
| <kbd>Space</kbd> <kbd>q</kbd><kbd>q</kbd> | `:qa` — quit all (`confirm` asks about unsaved buffers). |

<kbd>Space</kbd> <kbd>w</kbd> is the window prefix, as in nvim, where which-key
proxies it to <kbd>Ctrl</kbd>+<kbd>w</kbd>. Any <kbd>Ctrl</kbd>+<kbd>w</kbd>
command works after it: <kbd>Space</kbd> <kbd>w</kbd><kbd>v</kbd> splits,
<kbd>Space</kbd> <kbd>w</kbd><kbd>o</kbd> keeps only this window, and so on. The
menu shows the usual ones, and ignores the others.
These are the ones where nvim does something different:

| Key | Action |
| --- | --- |
| <kbd>Space</kbd> <kbd>w</kbd><kbd>d</kbd> | Close the window. |
| <kbd>Space</kbd> <kbd>w</kbd><kbd>m</kbd> | Toggle zoom: the window gets its own tab, and toggling again goes back to the layout. |
| <kbd>Space</kbd> <kbd>w</kbd><kbd>&gt;</kbd> / <kbd>&lt;</kbd> | Width +20 / −10 columns, nvim's amounts. |
| <kbd>Space</kbd> <kbd>w</kbd><kbd>+</kbd> | Height +10 lines. |
| <kbd>Space</kbd> <kbd>w</kbd><kbd>p</kbd> | Previous window. nvim has a window picker here; with two windows it lands in the same place. |

<kbd>Ctrl</kbd>+<kbd>l</kbd> moves windows in netrw too. netrw normally takes it
for refreshing the listing, which moves to <kbd>Space</kbd> <kbd>u</kbd><kbd>r</kbd>
in netrw buffers.

### Git (fugitive)

| Key | Action |
| --- | --- |
| <kbd>Space</kbd> <kbd>g</kbd><kbd>s</kbd> | `:Git` — status; `-` stages/unstages, `cc` commits. |
| <kbd>Space</kbd> <kbd>g</kbd><kbd>b</kbd> | `:Git blame` |
| <kbd>Space</kbd> <kbd>g</kbd><kbd>d</kbd> | `:Gdiffsplit` |
| <kbd>Space</kbd> <kbd>g</kbd><kbd>l</kbd> | `:Git log --oneline --decorate --graph` |

### Motion and editing

| Key | Action |
| --- | --- |
| <kbd>s</kbd> / <kbd>S</kbd> | Sneak forward/backward — `s{char}{char}` jumps to the nearest match. |
| <kbd>;</kbd> / <kbd>,</kbd> | Next/previous match (falls back to repeating `f`/`t`). |
| <kbd>z</kbd> / <kbd>Z</kbd> | Sneak as an operator target, e.g. `dzab` deletes to `ab`. |
| `ys` / `cs` / `ds` | Add / change / delete surround. Visual mode: <kbd>S</kbd>. |
| `gc` / `gcc` | Comment a motion / the current line. |
| <kbd>%</kbd> | Jump between matching keywords (`if`/`end`, tags), not just brackets. |
| <kbd>]</kbd><kbd>x</kbd> / <kbd>[</kbd><kbd>x</kbd> | Next/previous git conflict marker. |

**On `s`:** sneak takes over `s` and `S` in normal mode, replacing built-in
substitute-character (use `cl` for that). Same trade you already make with
flash.nvim. Sneak is conflict-aware by design — it uses `z`/`Z` for
operator-pending and leaves visual-mode `S` to vim-surround, so `cs`/`ds` and
`S` all still work. No configuration was needed for that.

Two things differ from flash.nvim and are worth knowing, because both read as
"`s` is broken":

- **It needs exactly two characters.** `s` followed by one character does
  nothing at all; there is no incremental mode that labels matches after the
  first keystroke.
- **As an operator it is `z`/`Z`, not `s`/`S`.** `dzab` deletes up to `ab`.
  `dsab` does *not* sneak — it hits vim-surround's delete-surround. That is the
  deliberate trade that keeps `cs"'` and `ds(` working.

`g:sneak#label` is **off**. With it on, `s{char}{char}` stops and waits for a
label keypress whenever more than one match is visible, which is easy to read
as a hang. With it off, the jump is immediate and `;`/`,` walk the remaining
matches.

### General

| Key | Action |
| --- | --- |
| <kbd>Space</kbd> <kbd>u</kbd><kbd>r</kbd> | Clear search highlight, refresh a diff, redraw (LazyVim's key). |
| <kbd>Space</kbd> <kbd>m</kbd><kbd>p</kbd> | Format the buffer, or the selection in visual mode — see [Formatting](#formatting). |
| <kbd>Ctrl</kbd>+<kbd>s</kbd> | `:write`, from normal, insert or visual mode (LazyVim's key). Under tmux, whose prefix is <kbd>Ctrl</kbd>+<kbd>s</kbd>, press it twice — same as in nvim. |
| <kbd>Space</kbd> <kbd>z</kbd> | `:Goyo` — distraction-free writing. |
| <kbd>Space</kbd> <kbd>y</kbd> | Yank to the system clipboard (also in visual). |
| <kbd>Space</kbd> <kbd>Y</kbd> | Yank to end of line, to the clipboard. |
| <kbd>Y</kbd> | Yank to end of line (consistent with `D` and `C`). |
| <kbd>n</kbd> / <kbd>N</kbd> | Next/previous match, recentred. |
| <kbd>&lt;</kbd> / <kbd>&gt;</kbd> | (visual) Indent, keeping the selection. |

Clipboard yanks are explicit on purpose. `clipboard=unnamed` would mean every
delete while editing a commit message silently clobbers the pasteboard.

The mouse is off, so terminal select-and-copy keeps working — matching
`disable_mouse` in your nvim hardtime config. Uncomment `set mouse=a` in the
keymaps section if you want it.

### LSP

These are **buffer-local and only applied once a server actually attaches**, so
`K` stays keywordprg and `gd` stays goto-local-definition everywhere else —
including in commit messages, where no server ever attaches.

| Key | Action |
| --- | --- |
| `gd` | Go to definition. |
| `gr` | References. |
| `gi` | Implementation. |
| `gt` | Type definition. |
| <kbd>K</kbd> | Hover docs. |
| <kbd>Space</kbd> <kbd>c</kbd><kbd>r</kbd> | Rename symbol. |
| <kbd>Space</kbd> <kbd>c</kbd><kbd>a</kbd> | Code action. |
| <kbd>[</kbd><kbd>d</kbd> / <kbd>]</kbd><kbd>d</kbd> | Previous/next diagnostic. |

Rename and code action are `<leader>cr` and `<leader>ca` because that is where
lspsaga has them in the nvim config. Formatting is <kbd>Space</kbd>
<kbd>m</kbd><kbd>p</kbd>, which tries a command-line formatter first and falls
back to the server — see [Formatting](#formatting).

Completion popup: <kbd>Tab</kbd>/<kbd>Shift</kbd>+<kbd>Tab</kbd> to walk it,
<kbd>Enter</kbd> to accept. Both fall through to their normal meaning when no
popup is open, so <kbd>Enter</kbd> still just breaks a line while writing prose.
In commit buffers, no popup opens while you type. There, <kbd>Tab</kbd> on the
first line opens one — see [In a commit message](#in-a-commit-message).

Diagnostics are deliberately quiet: signs in the gutter and an echo on the
cursor line, but **no virtual text**. The sign column is off globally and
turned on only for buffers with a server attached, so commit messages don't
lose two columns for nothing.

`pyright-langserver` is already on your `PATH` from npm, so python works with
no setup. For anything else, open a file of that type and run
`:LspInstallServer`. `:LspStatus` shows what's running.

### Formatting

This copies conform.nvim from the nvim config. <kbd>Space</kbd> <kbd>m</kbd><kbd>p</kbd>
formats the whole buffer, or the selection in visual mode. It uses the
filetype's command-line formatter if there is one, and otherwise falls back to
the language server — the same order conform uses.

| Filetype | Formatter |
| --- | --- |
| `json` | `jq .` |
| `sh`, `bash` | `shfmt -ln bash -i 2 -ci -sr -bn` (conform's flags) |

`gq` uses the same formatter in those filetypes, as it does in nvim under
LazyVim. Everywhere else, `gq` is vim's own line wrapping, so `gqip` still
rewraps prose in a commit message.

If the formatter fails, for example on invalid JSON, the buffer is left alone
and its error is echoed. That's why this isn't done with `'formatprg'`: when a
`'formatprg'` command fails, `gq` replaces the lines with its error message.

zsh is deliberately absent: shfmt's zsh mode rewrites `"$#"` to `"$"`.

### AI (Claude)

| Key | Mode | Where | Action |
| --- | --- | --- | --- |
| <kbd>Space</kbd> <kbd>a</kbd><kbd>c</kbd> | normal | In a commit message | Write the message for the diff of the commit. |
| <kbd>Space</kbd> <kbd>a</kbd><kbd>e</kbd> | visual | In each buffer that you can change | Ask for a change, and rewrite the selected lines. |
| <kbd>Space</kbd> <kbd>a</kbd><kbd>a</kbd> | visual | In each buffer | Ask a question about the selected lines. The answer opens in a popup. |

The keys exist only when `claude` is installed. The job runs in the background,
one at a time. The same key stops it, and it ends after 60 seconds.

One <kbd>u</kbd> brings the old text back. A text that changed during the job is
not replaced: the draft goes above it, and the rewritten lines open in a popup.

A draft keeps the type and scope that are already on line 1. In a squash, it
replaces the texts of all the commits.

In the popup, <kbd>j</kbd> and <kbd>k</kbd> scroll by one line, and
<kbd>Ctrl</kbd>+<kbd>d</kbd> and <kbd>Ctrl</kbd>+<kbd>u</kbd> by half a page.
<kbd>y</kbd> copies the whole answer to the clipboard. <kbd>q</kbd> or
<kbd>Esc</kbd> closes the popup.

### What goes to Claude

Nothing goes to Claude before you press one of these keys. Then vim sends:

- **For a draft:** the diff, up to 200 KB, the message so far, and the last 20
  commit subjects.
- **For the other two keys:** the selected lines, the type of the file, and your
  request.

The text of a secret file, such as `.env`, stays here. A draft has only its
name. The other two keys refuse the file, and also its part of a git diff or of
a commit message. They do not work in the git status window
(<kbd>Space</kbd> <kbd>g</kbd><kbd>s</kbd>), which can show such a diff too. The
list of these files is a copy of the `Read(...)` deny rules in the
[Claude settings](/dot_config/claude/settings.json.tmpl), and a test compares
them.

vim looks only at the names of files, so it does not find:

- a password inside a normal file,
- the text of a secret file in another buffer, such as the output of a plain
  `diff -u`.

Claude has no tools there, so it can only answer. The session is not stored on
this machine.

To turn the keys off in a repo, run `git config vim-ai.enabled false` in it. The
keys then only show a message.

## What routes here

`EDITOR` and `VISUAL` are exported from `dot_zshenv.tmpl`. Before that they
were never set anywhere, so most of these fell through to a bare, unconfigured
`vi`:

| Call site | What it does |
| --- | --- |
| `zsh/src/git.zsh` → `gcm` | Commit message, pre-filled `type(scope): ` with the staged diff below. |
| `git commit` | Commit message, with the staged diff below. |
| `lazygit/config.yml.tmpl` → <kbd>c</kbd> | Commit message, pre-filled `type(scope): ` with the staged diff below. |
| lazygit's own <kbd>C</kbd> | The same as `git commit`. |
| `zsh/src/git.zsh` → rebase resolver | Opens a conflicted file mid-rebase. |
| `git/config.tmpl` → `git edit-unmerged` | Opens every unmerged file at once. |
| `zsh/src/ls.zsh` → `ls_fzf_open` | `${EDITOR:-vi}` on the picked file. |
| `zsh/src/alias.zsh` → `zshrc_edit` | Edits `$ZDOTDIR/.zshrc`. |
| `SUDO_EDITOR` | `sudoedit`. |

For `git commit` and lazygit, the diff comes from `commit.verbose` in the
[git config](/dot_config/git/config.tmpl). It is below the scissors line, so git
removes it from the message, and vim shows it in colour. `gcm` writes its diff
as comments instead.

### In a commit message

With `gcm` and lazygit's <kbd>c</kbd>, the buffer opens with the cursor at the
end of the pre-filled `type(scope): `, already in insert mode. A plain
`git commit` (empty first line) opens in normal mode at the top instead.

| Key | Action |
| --- | --- |
| `:wq` | Commit. |
| `:cq` | Cancel the commit, also after a save. vim exits non-zero, which is how git and `gcm` detect it. |
| <kbd>Space</kbd> <kbd>g</kbd><kbd>m</kbd> | Put the last commit text of this repo above the message. One <kbd>u</kbd> takes it out. |
| <kbd>Space</kbd> <kbd>a</kbd><kbd>c</kbd> | Let Claude write the message — see [AI (Claude)](#ai-claude). |
| <kbd>Tab</kbd> | (insert) On the first line, complete the type, and the scope inside the brackets. The scopes come from the last 500 commits. |
| <kbd>]</kbd><kbd>s</kbd> / <kbd>[</kbd><kbd>s</kbd> | Next/previous misspelling. |
| <kbd>z</kbd><kbd>=</kbd> | Spelling suggestions. |
| <kbd>z</kbd><kbd>g</kbd> | Add word to the dictionary. |

Colour columns sit at 51 and 73 — the 50-char subject limit and the 72-char
body wrap.

When you quit without a save, vim cancels the commit if the message:

- is empty,
- is only a type prefix, such as `feat(x):`, or
- has unsaved changes.

`:q` on a full message that git wrote, such as for a merge or a squash, accepts
it. `:cq` always cancels, so use it after a save. In a buffer that `:Git commit`
opens inside a running vim, vim cancels nothing.

vim stores the message on each save and on each cancel, so the text is not lost
when a hook refuses the commit. It stores what git would commit: no comment
lines and no diff. The texts are in `$XDG_STATE_HOME/vim/commit/`, one file for
each repo, which only the user can read. A linked worktree has its own file. A
message that is only a type prefix does not replace the last text. When the
terminal closes before a save, the text is only in vim's swap file.

## Tests of the commit buffer

```sh
zsh tools/vim-test/run.zsh         # all test files
zsh tools/vim-test/run.zsh cancel  # only test_cancel.zsh
```

Run them from the root of the repo. They use the vim config of the checkout, not
the installed copy. They need no network, and make their commits in temporary
repos.

## Startup cost

Measured through a pty, three runs each:

| Config | Opening a commit message |
| --- | --- |
| No plugins (previous setup) | ~21.5 ms |
| Current, 13 plugins | ~36–39 ms |
| Current, opening a `.py` (LSP attaches) | ~46 ms |

The largest single cost is `vim-lsp-settings` at ~3.5 ms. Nothing is
lazy-loaded: vim-plug's own docs call on-demand loading "a hacky workaround…
not always guaranteed to work" and recommend it as a last resort, and at 37 ms
there is nothing to buy back.

## Settings worth knowing

- **State lives under `$XDG_STATE_HOME/vim`** — undo, swap, backup, viminfo and
  the spell word list, with the directories created on startup. Swap and backup
  use a trailing `//` so vim encodes the full path into the file name and two
  files with the same basename can't collide.
- **`spellfile` is set explicitly** to `$XDG_STATE_HOME/vim/spell/en.utf-8.add`.
  Without it `zg` fails with `E764` — vim only fills the option in on its own
  when a `spell` directory already exists inside `'runtimepath'`.
- **`undofile` is on**, so undo history survives closing a file.
- **`retrobox`** is the colorscheme — vim's bundled gruvbox port, matching the
  nvim theme with no plugin. True colour is enabled only when `$COLORTERM`
  advertises it.
- **`modeline` is set explicitly.** It's on by default, but it's load-bearing
  here: the `# vim: filetype=zsh` headers across `zsh/src/myscripts/*` depend
  on it. (vim's bundled `gitcommit` ftplugin turns it off for commit buffers,
  which is right — the staged diff in the buffer is untrusted text.)
- **`ttimeoutlen=10`** — without it, leaving insert mode lags a full second.
  Same reasoning as the shell's `bindkey -v` setup.
- **Indentation** defaults to 2 spaces (4 for python, tabs for `make`), with
  editorconfig-vim overriding per project.
- **Files reopen at the last cursor position**, except commit/rebase buffers.

## chezmoi filetypes

chezmoi source names aren't something vim can type on its own, so `*.tmpl`
files are re-detected against their name minus the `.tmpl` — `init.zsh.tmpl`
becomes zsh, `wezterm.lua.tmpl` becomes lua, `chezmoi.toml.tmpl` becomes toml.
`dot_zshenv` and `git/config` get explicit rules, since stripping `.tmpl` still
leaves a name vim can't place.

See ordering rule 2 above before adding to that block.

Known gap: `gpg-agent.conf.tmpl` lands on `template`. vim detects `.conf` via
`setf FALLBACK`, which by design loses to the `*.tmpl` rule. Harmless, and
special-casing it would undermine the generic approach.

## Still on nvim

Deliberately untouched — nvim is the IDE:

- `vimfind` and `vimrecent` (`zsh/src/search.zsh`)
- `fzf-listprojects` (`zsh/src/myscripts/`)
- lazygit's `editPreset: nvim`

`vimrecent` and `fzf-listprojects` both read `vim.v.oldfiles` out of a headless
nvim, so they're tied to nvim's history rather than vim's viminfo.
