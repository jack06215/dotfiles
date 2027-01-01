# tmux: a beginner's guide to *this* config

You have never used tmux before, and this config is not stock tmux — it rebinds
the prefix key and puts most day-to-day actions on **Alt** instead. Reading a
generic tmux tutorial online will teach you keys that do not work here.

This document is the one to read. Work through **Part 1** with a terminal open;
that is the 15 minutes that makes tmux click. Everything after is reference.

---

## Part 0 — What tmux is, in one minute

A terminal window gives you one shell. When you close it, everything running in
it dies. tmux fixes both problems:

1. **Splitting.** One terminal window can hold many shells, side by side, in
   tabs, laid out however you like.
2. **Persistence.** Your shells live inside a background *server*, not inside
   the terminal window. Close the window, your laptop lid, or your SSH
   connection — the programs keep running. Reconnect and everything is exactly
   where you left it.

That second point is the real reason people use tmux. A long build, a dev
server, a training run: start it in tmux, walk away, come back.

### The three nouns

Learn these words; every key below is named after one of them.

```
server ── the background process holding everything (you never see it)
 │
 ├── session ── a workspace. Usually "one project". Named, e.g. "dotfiles".
 │    │
 │    ├── window ── a tab inside that session. Numbered 1, 2, 3…
 │    │    │
 │    │    ├── pane ── a rectangle running one shell. Numbered 1, 2, 3…
 │    │    └── pane
 │    └── window
 └── session
```

Rough analogy: **session = project**, **window = tab**, **pane = split**.

You *detach* from a session (leave it running) and *attach* to it again later.

---

## Part 1 — Your first 15 minutes

### Step 1: install the plugin manager (do this first)

This config expects a plugin manager called **TPM**, and it is **not installed
on your machine right now**. Without it, tmux works fine but prints an error
line on startup and five plugins silently do nothing.

Run this once, in a normal terminal (not inside tmux):

```sh
git clone https://github.com/tmux-plugins/tpm ~/.local/share/tmux/plugins/tpm
```

> The path matters. Stock TPM installs to `~/.tmux/plugins/tpm`, but line 160 of
> `tmux.conf` points it at `~/.local/share/tmux/plugins`. Use the path above.

You will install the actual plugins in Step 8, once you know how to press a
prefix key.

### Step 2: start a session

```sh
tmux new -s learn
```

`new` creates a session, `-s learn` names it `learn`. Your prompt comes back
looking normal, but there is now a **status bar across the top** of the window.
You are inside tmux.

### Step 3: the prefix key

tmux needs a way to tell "this keystroke is for tmux" apart from "this keystroke
is for the program in the pane". It uses a **prefix**: press it, release it, then
press the real key.

> **In this config the prefix is `Ctrl-s`.**
> (Stock tmux uses `Ctrl-b`. It has been unbound here — it will not work.)

So when this document writes **`prefix + r`**, you press `Ctrl-s`, let go, then
press `r`. It is two separate keystrokes, not a chord.

Try it now: **`prefix + ?`** opens the full list of every key binding. Scroll with
arrows or `j`/`k`, search with `/`, quit with `q`. You will not understand most
of it yet — the point is that this list always exists when you forget something.

<details>
<summary>Why <code>Ctrl-s</code>, and the one trap it has</summary>

`Ctrl-s` is easier to reach than `Ctrl-b` and rarely used by shells. The trap:
in a classic terminal `Ctrl-s` means "freeze output" (XOFF) and `Ctrl-q`
unfreezes it. If a stray `Ctrl-s` ever reaches your shell, the terminal appears
to hang. Your zsh config already disables this (`stty -ixon` in
`dot_config/zsh/src/pet.zsh`), so it should never bite you here — but if you SSH
to a machine without that setting and the terminal freezes, press `Ctrl-q`.

</details>

### Step 4: the Alt shortcut layer (this config's big idea)

Most tmux setups make you press the prefix for everything. This one puts the
common actions on **Alt** with *no prefix at all* — one chord, instant.

**On macOS, `Alt` is the `Option` key.** Your WezTerm config already makes Option
send a real Alt (`send_composed_key_when_left_alt_is_pressed = false`), so this
works out of the box. If Alt keys type `∆` and `¬` instead of doing things, jump
to [Troubleshooting](#troubleshooting).

> **Either Option key works.** GlazeWM, the tiling window manager on this
> machine, used to bind plain `alt` and swallowed most of the keys below before
> tmux could see them. Its config now reserves plain Alt + letter/digit for
> tmux — everything GlazeWM owns carries `ctrl` or `shift` too, or uses an arrow
> key. See [Troubleshooting](#troubleshooting) if an Alt key ever goes dead.

Throughout this doc, **`M-`** means Alt/Option. `M-v` = hold Option, press `v`.

Try these three right now:

| Press | What happens |
|---|---|
| `M-v` | Splits the pane — new shell **below** |
| `M-b` | Splits the pane — new shell **to the right** |
| `M-x` | Closes the current pane (asks `y/n` first) |

You now have panes. Note that new panes open in the **same directory** as the
pane you split from — `cd` once, split freely.

### Step 5: move between panes

`M-h` `M-j` `M-k` `M-l` — left, down, up, right.

These are vim's direction keys: `h` is left because it is the leftmost, `l` is
right, `j` points down, `k` points up. Same layout used by nvim, `less`, and
copy mode. Learning them once pays off everywhere.

Make a 3-pane layout (`M-v`, then `M-b`) and hop around until it is automatic.

**`M-z` zooms** the current pane to fill the whole window; `M-z` again restores
the layout. Use it constantly — for reading a long error, running a test suite,
anything that needs room. The other panes are not gone, just hidden.

To **resize** a pane you need the prefix, because these are rarer:
`prefix + <` and `prefix + >` (narrower/wider), `prefix + =` and `prefix + +`
(shorter/taller). These *repeat*: after one prefix you can tap `>>>>` to keep
growing, as long as you do not pause for more than half a second.

### Step 6: windows (tabs)

Panes are for things you watch at once. Windows are for switching context.

| Press | What happens |
|---|---|
| `M-c` | New window (again, inherits the current directory) |
| `M-1` … `M-9` | Jump straight to window 1–9 |
| `M-,` / `M-;` | Previous / next window |
| `prefix + X` | Kill this window (capital X; asks `y/n` first) |

Create a couple of windows and watch the middle of the status bar — it lists
them, with the current one on a highlighted purple tile.

Windows are numbered from **1**, not 0, so `M-1` is the leftmost. (`M-0` is
wired to window 10, which is where the tenth one naturally lands.)

### Step 7: detach and re-attach — the payoff

In one pane, start something long-running:

```sh
ping -i 2 example.com
```

Now press **`M-d`** (detach). tmux vanishes and you are back at your plain
terminal — but nothing was killed. Confirm it:

```sh
tmux ls
```

```
learn: 3 windows (created ...) 
```

Come back:

```sh
tmux a -t learn      # "attach to session named learn"
```

The ping has been running the whole time. **This is tmux.** You can close the
terminal window entirely, even reboot the terminal app, and `tmux a` brings the
session back.

Command-line essentials for session juggling:

```sh
tmux new -s work     # create a session called "work"
tmux ls              # list sessions
tmux a               # attach to the most recent session
tmux a -t work       # attach to a specific one
tmux kill-session -t work
tmux kill-server     # nuke everything (rarely what you want)
```

### Step 8: install the plugins

Back inside tmux, press **`prefix + I`** — that is `Ctrl-s`, then capital `I`
(Shift+i).

The status bar shows "Installing plugins..." for a few seconds, then
"Done". The plugins listed at the bottom of `tmux.conf` are now live; see
[Part 4 — Plugins](#part-4--plugins) for what they do. One of them,
tmux-powerline, redraws the whole bar, so it will look different afterwards —
[Part 3](#part-3--reading-the-status-bar) is the guide to it.

If nothing happens at all, TPM did not get cloned — redo Step 1.

If the bar comes up peppered with `?` boxes or blank gaps, the terminal font has
no powerline glyphs. WezTerm here is set to **PlemolJP Console NF**, which does;
if you are in some other terminal, either point it at a
[Nerd Font](https://www.nerdfonts.com/) or set
`TMUX_POWERLINE_PATCHED_FONT_IN_USE="false"` in
`~/.config/tmux-powerline/config.sh` to fall back to ASCII separators.

### Step 9: reload after editing the config

**`prefix + r`** re-reads `tmux.conf` and flashes "Reloaded!" in the status bar.
You will use this every time you change a keybinding. No restart needed.

> ⚠️ These dotfiles are managed by **chezmoi**. Do not edit
> `~/.config/tmux/tmux.conf` directly — the next `chezmoi apply` will overwrite
> it. Edit the source instead:
>
> ```sh
> chezmoi edit ~/.config/tmux/tmux.conf   # opens the repo copy
> chezmoi apply                           # writes it to ~/.config
> ```
>
> then `prefix + r` inside tmux. The real file lives at
> `dot_config/tmux/tmux.conf` in your dotfiles repo.

That is the whole core. Everything below is detail you can pick up as you need
it.

---

## Part 2 — Full key reference

`prefix` = `Ctrl-s`. `M-` = Alt/Option. Keys with **no prefix** are single
chords; press them any time.

### Panes

| Key | Action |
|---|---|
| `M-h` `M-j` `M-k` `M-l` | Move focus left / down / up / right |
| `M-v` | Split → new pane **below**, same directory |
| `M-b` | Split → new pane **right**, same directory |
| `M-y` | Split right, then fix width to 100 columns (a reading/reference pane) |
| `M-t` | Split below, then fix height to 16 rows (a "terminal drawer") |
| `M-z` | Zoom / unzoom this pane |
| `M-x` | Kill this pane (confirms first) |
| `prefix + \|` | Split right — **does not** inherit the directory |
| `prefix + -` | Split below — **does not** inherit the directory |
| `prefix + <` `>` | Narrower / wider (repeatable) |
| `prefix + =` `+` | Shorter / taller (repeatable) |

The `M-` splits carry your current directory over; the `prefix + |` / `prefix + -`
pair deliberately do not, for when you want to start fresh in `$HOME`.

`M-y` and `M-t` exist because "a fixed-width side pane" and "a short pane at the
bottom" are the two layouts you end up building by hand over and over.

### Windows

| Key | Action |
|---|---|
| `M-c` | New window in the current directory |
| `M-1` … `M-9` | Go to window 1–9 |
| `M-0` | Go to window 10 |
| `M-,` | Previous window |
| `M-;` | Next window |
| `prefix + X` | Kill this window (confirms first) |
| `prefix + ,` | Rename this window |

Renaming is worth the habit once you have four windows — the window list becomes
`1 edit  2 server  3 logs` instead of three identical `zsh`es.

### Sessions

| Key | Action |
|---|---|
| `M-d` | Detach (leave everything running) |
| `M-s` | Session picker — fuzzy tree, newest first |
| `M-i` | Toggle to the previous session and back |
| `prefix + $` | Rename this session |

`M-s` opens a searchable list; type to filter, `Enter` to switch, `q` to cancel.
It hides the session you are already in, plus the two popup sessions below, so
the list only ever shows somewhere useful to go. (It does *not* hide the
`claude-…` and `copilot-…` sessions created by
[agent-hatch](#agent-hatch-in-detail) — use `prefix + u` for those.)

`M-i` is the session equivalent of `cd -` — flip between two projects with one
key.

### Popup scratch sessions

| Key | Action |
|---|---|
| `M-w` | Floating **scratch** session (80% × 80%) |
| `M-r` | Floating **monitor** session (90% × 95%) |

These open a session in a floating window on top of your layout. To dismiss the
popup press **`M-d`** (detach) or type `exit` — pressing `M-w` again from inside
would just stack another popup, since your keys are now going to the popup's
session. They are *persistent*: whatever you leave running in `scratch` is still
there next time you press `M-w`.

Use `M-w` for the throwaway command you do not want to disturb your layout for
(`git status`, a quick `curl`, some arithmetic). Use `M-r` for long-lived
monitoring — `btop`, `lazygit`, log tails — since it is nearly full-screen.

### Copy mode (scrollback, search, copy)

Your shell's own scrollback is not how you scroll in tmux. tmux keeps 50,000
lines of history per pane, and you read it in **copy mode**.

| Key | Action |
|---|---|
| `M-m` | Enter copy mode |
| mouse wheel up | Also enters copy mode |
| `prefix + [` | Also enters copy mode (stock tmux key, still works) |

Once inside, the keys are vim's:

| Key | Action |
|---|---|
| `h` `j` `k` `l` | Move by character / line |
| `w` `b` | Word forward / back |
| `0` `$` | Start / end of line |
| `g` `G` | Top / bottom of history |
| `Ctrl-u` `Ctrl-d` | Half page up / down |
| `/` then text | Search **down**, `Enter` to run |
| `?` then text | Search **up** |
| `n` `N` | Next / previous match |
| `v` | Start selecting |
| `V` | Select whole lines |
| `Ctrl-v` | Rectangle (column) selection |
| `y` or `Enter` | **Copy** and leave copy mode |
| `Escape` or `q` | Leave without copying |

Copying puts the text on your **real system clipboard** — `Cmd-v` works in any
Mac app afterwards. It also works over SSH (the config uses OSC 52, which sends
the clipboard through the terminal connection itself).

To paste *into* a tmux pane:

| Key | Action |
|---|---|
| `M-p` | Paste the system clipboard |
| `prefix + ]` | Paste tmux's own last-copied buffer |

`Cmd-v` also works normally — `M-p` exists so your hands can stay on the
keyboard, and so it behaves identically on Linux.

### Mouse

The mouse is enabled. You can click a pane to focus it, click a window name in
the status bar to switch, drag a border to resize, and drag across text to
select — releasing the drag copies to the clipboard automatically.

> **Gotcha:** with mouse mode on, tmux intercepts drags, so your terminal's own
> text selection (for copying multiple panes at once, or a URL that spans a
> pane border) is shadowed. Hold **`Shift`** while dragging to bypass tmux and
> select the raw terminal window instead.

### Still-available stock tmux keys

The config only *adds* to tmux's defaults, so anything you read in generic
documentation still works — just with `Ctrl-s` as the prefix instead of
`Ctrl-b`:

| Key | Action |
|---|---|
| `prefix + ?` | List every binding (searchable) |
| `prefix + :` | tmux command prompt — run any command by name |
| `prefix + d` | Detach |
| `prefix + c` | New window |
| `prefix + w` | Window/session tree picker |
| `prefix + z` | Zoom pane |
| `prefix + !` | Break the current pane out into its own window |
| `prefix + x` | Kill pane (lowercase — same idea as `M-x`) |
| `prefix + Ctrl-s` | Send a literal `Ctrl-s` through (see below) |

`prefix + Ctrl-s` matters when you run tmux **inside** tmux — usually when you
SSH into a machine that also uses tmux. Press it and the keystroke goes to the
*inner* tmux, so `prefix + Ctrl-s` then `c` makes a window on the remote one.

---

## Part 3 — Reading the status bar

The bar sits at the **top** of the window and is drawn by **tmux-powerline**
(Part 4). Three regions:

```
 TMUX  dotfiles  A0229   master ↑2 +1 ~3 ?2      1 zsh•  2 nvim   3 build     󰚩 ●2 ●1  ~/…/dotfiles  87%  Sun  2026-08-23  23:40
└──────────────────── left ────────────────────┘        └──── windows ────┘        └──────────────────── right ────────────────────┘
```

Every tile disappears when it has nothing to say, so the bar is usually shorter
than that.

### Left — where you are

| Tile | Meaning |
|---|---|
| `TMUX` | Resting state: nothing latched. |
| `PREFIX` (red) | You pressed `C-s` and tmux is waiting for the second key. When you are not sure whether a keypress registered, this is the answer. |
| `COPY` (yellow) | The pane is in copy mode (`M-m`). |
| `SUSPEND` (orange) | `M-q` handed the keyboard to a nested tmux; the whole bar greys out too. |
| `dotfiles` | **Session** name — what `M-s` switches between. Inside an agent popup it reads `claude-…` or `copilot-…`. |
| `A0229` | Hostname. Redundant locally, the thing you want over SSH. |
| ` master ↑2 +1 ~3 ?2` | Git state of the current pane's directory (below). |

The git tile, piece by piece:

| | |
|---|---|
| ` master` | Branch name. A short SHA instead means HEAD is detached — mid-rebase, or a tag or commit checked out directly. |
| `↑2` `↓1` | Commits ahead of / behind the upstream branch. Stale until you `git fetch`; git only knows what it last heard. |
| `✓` | Working tree clean. Replaces all four counters below. |
| `+3` | Staged, ready to commit. |
| `~5` | Tracked files changed but not staged. |
| `?2` | Untracked files. |
| `!1` | Merge conflicts. |

Outside a git repository the tile vanishes entirely.

### Middle — the window list

One entry per window, numbered the way `M-1`…`M-9` expect. The current window is
the highlighted purple tile; a `Z` in it means the pane is zoomed (`M-z`).

A yellow `•` after a window name means output appeared there while you were
looking somewhere else — `monitor-activity` is on and that dot is the entire
notification, nothing pops up. A red `!` is a terminal bell.

### Right — what wants your attention

| Tile | Meaning |
|---|---|
| `󰚩 ●2 ●1 ●3` | Coding agents — Claude Code and Copilot together — by state: **yellow** waiting on you, **green** idle and finished, **red** still working. The same three colours the `prefix + u` picker uses — the bar says *how many*, the picker says *which*, and which agent. A [factory run](#factory-runs) counts too: red during the run, green after it. Gone when there is no agent and no factory run. |
| `~/…/dotfiles` | Current pane's directory, truncated from the left so the tail stays readable. |
| `󰚥` / `87%` | Battery: a plug on AC, a percentage (red under 50%) once discharging. |
| `Sun 2026-08-23 23:40` | Clock. |

### What it costs

The bar redraws every **5 seconds**. Each redraw is *two* shell processes — one
for the whole left side, one for the whole right — not one per tile, so adding a
segment is cheaper than it looks. The custom tiles are written for it: the git
tile is a single `git status` call (with `--no-optional-locks`, so it never
fights lazygit for `.git/index.lock`), and the agents tile is a single
`tmux list-panes`, because each agent writes its own status onto its pane.

`PREFIX` and `COPY` are the exception — those are tmux format conditionals rather
than script output, so they light up on the keypress instead of waiting for the
next tick.

### Changing it

Everything lives in `~/.config/tmux-powerline/`, chezmoi-managed like the rest of
this config:

| File | What is in it |
|---|---|
| `config.sh` | Refresh interval, side lengths, per-segment options. |
| `themes/mocha.sh` | The Catppuccin Mocha palette, and which tiles appear on each side in what order. |
| `segments/vcs_status.sh` | The git tile. |
| `segments/agents.sh` | The agents tile. |

To add one of the stock segments — memory, weather, kubernetes context, a second
clock in UTC — put its name in one of the two arrays at the bottom of
`themes/mocha.sh` and reload with `prefix + r`. The commented-out lines there
show the syntax, and

```console
$ ls ~/.local/share/tmux/plugins/tmux-powerline/segments/
```

lists everything that ships with the plugin. When a tile renders as nothing,

```console
$ ~/.local/share/tmux/plugins/tmux-powerline/doctor.sh
```

prints every resolved setting and the dependencies each segment needs, which is
almost always the answer.

---

## Part 4 — Plugins

Installed via TPM (`prefix + I` to install, `prefix + U` to update, all of them
listed at the bottom of `tmux.conf`) — except agent-hatch, which lives in this
repo and arrives with `chezmoi apply`.

| Plugin | Key | What it does |
|---|---|---|
| **extrakto** | `prefix + Tab` | Fuzzy-picks any word, path, URL, or git hash *visible in the pane* and copies or inserts it. Instead of mousing over a long path, hit `Tab` and type a few letters of it. |
| **tmux-copy-toolkit** | `prefix + S` | "Easycopy" — labels every copyable token on screen; press the label to copy it. |
| | `prefix + Q` | Quickcopy — copy by pattern match. |
| | `prefix + P` | Quickopen — open a path or URL from the screen. |
| | `prefix + W` | Copy a whole line by label. |
| **tmux-fingers** | `prefix + F` | Same family: overlays letter hints on paths/hashes/IPs; press a hint to copy. |
| **tmux-suspend** | `M-q` | Freezes the *outer* tmux so every key passes to a nested inner tmux (over SSH). The bar greys out and the left tile reads `SUSPEND`; `M-q` again resumes. |
| **agent-hatch** | `prefix + y` | A menu to pick an agent — Claude Code or Copilot CLI — and open it for the current directory in a popup, in its own tmux session. |
| | `prefix + u` | The picker: every running agent, with live `working` / `waiting` / `idle` status. |
| **tmux-powerline** | — | Draws the whole status bar (Part 3). No keys of its own; it is declared last in `tmux.conf` because it overwrites `status-left`, `status-right` and the window-status formats, and whichever plugin loads last wins. |

There is a lot of overlap between extrakto, copy-toolkit, and fingers. Do not
try to learn all three. Start with **`prefix + Tab`** (extrakto) — it covers the
common case — and ignore the others until you hit something it does not do.

### agent-hatch, in detail

The other plugins are single-key conveniences. This one is a workflow, so it
gets its own section.

**The problem it solves.** If you run coding agents one-per-project — Claude
Code in one, Copilot CLI in another — you end up with a dozen of them and no way
to tell which are finished without opening each one. This puts each agent in its
own tmux session and gives you one list showing which need you, whichever agent
it is.

| Key | Action |
|---|---|
| `prefix + y` | Pick an agent, then launch — or re-attach to — its session for the **current pane's directory**, in a popup |
| `M-d` (or `prefix + d`) | Close the popup. The agent **keeps running** |
| `prefix + u` | Open the picker |

`prefix + y` opens a small menu, drawn the same way as the which-key one and in
the same spot:

```
┌──── Launch agent ────┐
│ Claude           (c) │
│ Copilot          (o) │
│ Agy              (a) │
│ Resume           (r) │
│──────────────────────│
│ Picker           (u) │
└──────────────────────┘
```

One more key picks the agent; `r` brings back a past conversation (see
[Resume](#resume-a-past-conversation) below); `u` there is the picker, the same
as `prefix + u`.

Inside the picker:

| Key | Action |
|---|---|
| `↑` `↓` | Move; typing anything filters (by agent name too) |
| `Enter` | Jump to that agent |
| `Ctrl-x` | Stop the highlighted agent or [factory run](#factory-runs) |
| `Ctrl-y` | Copy its location (`session:window.pane`) and close |
| `Esc` | Close the picker |

Agents that need you (`waiting`, `idle`) sort to the top. Each row also says
which agent it is and carries an **age** column — how long since that agent
last changed state: took a prompt, asked you something, finished.

#### Factory runs

`claude_factory_run` runs one plan, or a queue of several plans, in a tmux
session of its own. Its window is a dashboard with three panes: Progress, Live
and Event log. The whole run has one row in the picker, from its start until
you close the dashboard.

- **Name:** `claude` while an agent works. It is `claude-factory` while the
  driver works alone, such as during a check, and after the end.
- **State:** `working` during the run, and `idle` after it.
- **Age:** on a `claude-factory` row, the age of the run. After the end, it is
  the time since the end. On a `claude` row, it is the age of the agent's state,
  as for every agent.
- **`Ctrl-x`:** stops the run at any time, also while an agent works. The
  dashboard stays, and the row becomes `idle`. On a run that has ended, `Ctrl-x`
  closes the dashboard.

When the run ends, a notification comes at once. The three panes stay open, so
you can read them later. Then press a key in the Event log:

| Key | Action |
| --- | --- |
| `q` | Close the dashboard with its tmux session |
| `Enter` | Close Progress and Live, and get a shell under the report |

Both keys also remove the row.

A notification can also come during the run. It names the tmux session of the
run. The driver of the monorepo sends one when an agent waits for a usage limit,
and when a plan of a queue did not complete and the queue goes on. The README of
`claude_factory` in the monorepo describes these two events.

For this, `claude_factory_run` gives the driver the flag `--notify-command`, but
only when the driver knows it. With an older checkout of the monorepo, only the
notification at the end comes. If you give a `--notify-command` of your own, it
replaces the notifications during the run.

A terminal that switched to the session of the run, such as with `M-s`, shows
another session when that session closes. It takes the most recently active one,
which is most often the one from before. This holds for `q`, for `Ctrl-x` after
the end, and for `tmux kill-session`. If there is no other session, the terminal
leaves tmux. With `q`, a popup of the picker still closes, and a `tmux attach`
from a shell goes back to the shell.

The terminal keeps the client flag `no-detach-on-destroy` until it detaches. So
after one visit to a run, closing the session that it shows moves it to another
one.

A run that you start without `claude_factory_run` has a row only while one of
its agents works.

The tmux session of a run has the name of its plan:

- **One plan:** `factory-<plan>`.
- **A queue:** `factory-<first plan>+<number of the others>`. A queue of three
  plans that starts with `my-plan` is `factory-my-plan+2`.
- **A second dashboard of the same plan:** the name gets `-2` at its end, then
  `-3`.

Characters other than letters, digits, `_` and `-` become `-`.

To attach to the session from outside tmux:

```sh
tmux attach -t '=factory-<plan>'
```

To stop the run and close its session:

```sh
tmux kill-session -t '=factory-<plan>'
```

The `=` makes tmux take only the session with exactly this name. Without it,
tmux also takes a session whose name only starts with the target, such as
`factory-<plan>-2`. The quotes are needed because zsh reads an unquoted word
that starts with `=` as the path of a command.

When Progress or Live is gone, this command opens it again:

```sh
claude_factory_dashboard <plan>
```

It opens each of the two that is missing. Any plan of a queue finds the
dashboard of the queue. The command also works after the end of the run, while
the dashboard is still there. Outside a repo, it looks at the dashboards of all
repos.

The command does not take you to the session. Use `M-s`, or `tmux attach` from
outside tmux. It does not find a session that started before this command
existed.

#### Where the status comes from

Each agent reports its own. Hooks in its config call
`~/.config/tmux/agent-hatch/hooks/status.sh` at the moments its status
changes, and that script writes the status onto the agent's own tmux pane; the
picker and the status bar tile read it back with one `tmux list-panes`. The
hooks live with each agent and chezmoi deploys them:

| Agent | Hook config in this repo |
|---|---|
| Claude Code | the `hooks` block in `dot_config/claude/settings.json.tmpl` |
| Copilot CLI | `dot_config/private_copilot/hooks/agent-hatch.json.tmpl` |
| agy (Antigravity CLI) | `dot_gemini/config/hooks.json.tmpl` |

A factory run has no hooks. Its launcher, `claude_factory_run` in
`dot_config/zsh/src/claude.zsh.tmpl`, writes the record of the run onto the pane
of the Event log. This record is the pane option `@hatch_run`, and it has the
same form as `@hatch`, the record of an agent. When a pane has both, the record
of the agent wins. So a run never has two rows.

An agent reads its hooks when it starts, so one that was already running when
they were installed shows up once you restart it. Copilot also shows up only
after its **first prompt**: it loads hooks after its session has started, so
the "session started" report never arrives.

agy has no hook for a permission prompt, so an agy that waits for your
permission shows as `working`, not `waiting`, and rings no bell. It does show
`waiting` when it asks you a question, and `idle` when it finishes.

<details>
<summary>What "jump" actually does, and why sessions show up twice</summary>

The picker lists **agents**, not tmux sessions. So two agents in one project get
two rows, and an agent you started by hand in an ordinary pane gets a row too.

That distinction changes what `Enter` does:

- A **dedicated** agent (one `prefix + y` created, living in a
  `claude-…` or `copilot-…` session) — tmux switches you to the window you
  launched it from, then resumes it in a popup over that window.
- A **loose** agent (one you started by typing `claude` or `copilot` in a normal
  pane) — tmux just focuses that pane where it is.

Pressing `prefix + u` *from inside a popup* closes the popup first, then opens
the picker full-size on the real client — so you never get a popup inside a
popup.

An agent started *by* another agent in the same pane — `claude -p` from a
script, Copilot asked for a second opinion through Claude's shell tool — does
not take over that pane's row. Each pane belongs to the session that claimed it
first, and only the agent on the pane's own terminal can claim one.

</details>

#### It fits the popup pattern you already know

`prefix + y` is the same idea as `M-w` and `M-r` from
[Popup scratch sessions](#popup-scratch-sessions): a separate tmux session shown
floating over your layout. Everything you learned there applies — `M-d` dismisses
it, whatever is inside keeps running, and pressing the launch key again from
*inside* the popup is refused rather than stacking another one.

The one difference is that the session name is derived from the agent and your
directory. So `prefix + y` `c` in `~/workspace/jack06215/dotfiles` always
returns you to *that* project's Claude, and `prefix + y` `o` to its Copilot —
two separate sessions, not a shared scratchpad.

#### Resume a past conversation

The picker (`prefix + u`) lists agents that are **running now**. `prefix + y`
`r` is for one you are **no longer running**: you closed Claude, rebooted, or
want yesterday's conversation back with its context.

It opens atuin's thread picker (the same list as `atuin resume`) in a popup,
starting on the current repository's conversations; `ctrl-r` there widens it.
Pick one, and its agent starts in its own dedicated session in that popup, the
same as a `prefix + y` `c` launch: `M-d` hides it while it keeps running, the
picker and the status bar show it, and its bells reach the window you started
from.

Two differences from a normal launch:

- **One session per conversation, not per directory.** A resumed conversation
  gets its own `claude-resume-…` session, so a directory can have its fresh
  Claude and a resumed one side by side. `prefix + y` `c` returns to the fresh
  one; reach the resumed one through `prefix + u`, or pick the same
  conversation again with `prefix + y` `r`, which re-attaches.
- **A conversation that is already open is not run twice.** For one that may
  be open in a running agent, atuin's chooser highlights *fork*, which resumes
  a copy under a new session id. If you pick the plain resume line anyway and a
  pane is running that session, the popup jumps to that pane instead.

The entry appears only where atuin captures conversations (`[threads]
enabled`). This config captures them on every machine; on the company one,
atuin's cloud is blocked, so they never leave that machine.

#### Those `claude-…` and `copilot-…` entries in `M-s`

The `M-s` session picker filters out `scratch` and `monitor`, but it knows
nothing about agent-hatch — so every dedicated agent session appears in that
list as a cryptic `claude-<hash>` or `copilot-<hash>`. That is expected, not a
bug. Use `prefix + u` to navigate agents; it shows the project path and status
instead of a hash.

#### Bells

The same hooks ring the terminal bell when an agent **finishes a turn** or
**asks you something** — a question, or a permission prompt. tmux marks the
window with a red `!` (Part 3), and for an agent in a popup the bell is forwarded
to the window you launched it from, so you notice a finished run without opening
the picker. There is nothing to set up.

Claude Code rings for its own permission prompts already —
`"preferredNotifChannel": "terminal_bell"` in `settings.json` — so that one hook
stays quiet rather than ring twice. Claude also rings once more by itself when a
finished session has sat unanswered for a minute
(`messageIdleNotifThresholdMs` in `~/.config/claude/.claude.json`, which
chezmoi does not manage). Copilot rings for nothing on its own (its `beep`
setting is off), so every one of its bells comes from the hooks.

Set `@hatch_forward_bell 'off'` in `tmux.conf` to stop the forwarding from
popups.

> **Why hooks, when upstream dropped them.** agent-hatch is a fork of
> [craftzdog/tmux-claude-hatch](https://github.com/craftzdog/tmux-claude-hatch)
> (the plugin this config used to load from TPM as
> `tmux-claude-session-manager`). Upstream reads the session files Claude Code
> writes about itself — no setup, but Claude-only by design. Every agent has
> hooks, so this fork reports through them instead, and one picker covers them
> all. The fork lives in this repo rather than under TPM because its other half
> is that hook config, which has to change together with it. (If a hooks block
> calling `tmux-claude-session-manager/scripts/state.sh` ever reappears, it is
> left over from the plugin's much older hook-based version — delete it.)

#### Adding an agent

Gemini CLI, say:

1. Give it hooks that call `status.sh gemini <state>`. The header of
   `~/.config/tmux/agent-hatch/hooks/status.sh` maps each state to the Claude and
   Copilot events, and lists Gemini's equivalents.
2. Put it in the `prefix + y` menu, in `tmux.conf` above agent-hatch's
   `run-shell` line:

   ```tmux
   set -g @hatch_agents 'claude copilot gemini'
   ```

   It gets `g` in the menu; `set -g @hatch_gemini_key 'x'` picks another.

That is all — no new binding. The picker and the status bar pick it up from its
hooks.

#### Options

All optional, all set in `tmux.conf` **above** agent-hatch's `run-shell` line:

```tmux
set -g @hatch_launch_key      'y'               # prefix key: the launch menu
set -g @hatch_agents          'claude copilot'  # the agents in it, in order
set -g @hatch_claude_key      'c'               # an agent's key in the menu (per agent;
                                                #   copilot 'o', gemini 'g', else its initial)
set -g @hatch_claude_command  'claude'          # command run in new sessions (per agent)
set -g @hatch_claude_args     ''                # extra args appended to it (per agent)
set -g @hatch_list_key        'u'               # prefix key: open the picker (also its menu key)
set -g @hatch_resume_key      'r'               # the Resume entry's key in the menu
set -g @hatch_popup_width     '90%'             # popup width
set -g @hatch_popup_height    '90%'             # popup height
set -g @hatch_fzf_options     ''                # extra options for the fzf picker
set -g @hatch_sort            'status'          # or 'recent': newest activity first
set -g @hatch_forward_bell    'on'              # highlight origin window on a bell
```

Your config sets only `@hatch_agents`, to `'claude copilot agy'`. Every other
option is on its default above.

`prefix + y` and `prefix + u` are free in this config — nothing else claims
them — so there is no conflict to worry about. With a single agent in
`@hatch_agents` and no Resume entry there is nothing to pick, and `prefix + y`
skips the menu.

**Requirements, all already met here:** tmux ≥ 3.3, `fzf`, and agents that run
hooks — Claude Code, Copilot CLI with its hooks directory
(`$COPILOT_HOME/hooks/`), and agy with `~/.gemini/config/hooks.json`.

---

## Part 5 — Recipes

**Set up a project workspace**

```sh
cd ~/workspace/jack06215/dotfiles
tmux new -s dotfiles
```

Then `M-b` for a side pane, `M-t` for a short one at the bottom, `M-c` for a
second window. Detach with `M-d` when you stop for the day; `tmux a -t dotfiles`
tomorrow puts it all back.

Or let `work` build the panes: it asks for a name and opens a new window with an
editor pane above a logs pane and a shell pane.

**Run something long over SSH**

```sh
ssh server
tmux new -s build
./long-build.sh
```

`M-d`, then close your laptop. Later: `ssh server`, `tmux a -t build` — the
build carried on without you. This works even if the SSH connection *drops*,
which is the real reason to do it.

**Read a huge error you just triggered**

`M-z` to zoom, `M-m` to enter copy mode, `?` to search backwards for `error`,
`n`/`N` between matches, `v` and `y` to copy the relevant part, `q` to exit,
`M-z` to unzoom.

**Compare two files side by side**

`M-y` gives you a fixed 100-column pane on the right — wide enough for code,
narrow enough to leave room. Open one file in each.

**Get a path off the screen and into your command**

`prefix + Tab`, type a few characters of the path, `Enter`. Much faster than
selecting it with the mouse.

**Run agents on three projects at once**

In each project's session, `cd` to the project root and press **`prefix + y`**,
then `c` for Claude or `o` for Copilot — the agent opens in a popup, in its
own tmux session tied to that directory. Give it a task, then `M-d` to dismiss
the popup and carry on working; it keeps running.

When you want to know who is done, **`prefix + u`** from anywhere. The picker
lists all three with `working` / `waiting` / `idle`, the ones needing you at the
top, and a live preview of each screen. `Enter` drops you back into one,
`Ctrl-x` stops a finished one.

That is the whole loop: `prefix + y` to start, `M-d` to walk away,
`prefix + u` to check back. See [Part 4](#agent-hatch-in-detail) for details.

---

## Troubleshooting

**Alt keys type `∆ ˚ ¬ √` instead of switching panes.**
Your terminal is treating Option as a character-composition key. In WezTerm this
is already handled by your dotfiles. In other terminals:
- **Terminal.app** — Settings → Profiles → Keyboard → check *Use Option as Meta
  key*.
- **iTerm2** — Settings → Profiles → Keys → set Left Option to *Esc+*.

**Alt keys do nothing at all.**
Something above tmux is eating them. A global hotkey app grabs the key at the OS
level, so it never reaches the terminal — which reads as "the key does nothing"
rather than as an obvious clash.

On this machine that was **GlazeWM**, whose bindings all used to sit on plain
`alt`. It collided with most of this config: `M-h/j/k/l`, `M-v`, `M-t`, `M-r`,
`M-m`, `M-s`, `M-d` and `M-1`–`M-9`.

The fix is already applied. GlazeWM's config now reserves **plain Alt + a bare
letter or digit for tmux**; everything the window manager owns carries `ctrl` or
`shift` alongside `alt`, or uses an arrow key:

| Now belongs to | Keys |
|---|---|
| **tmux** | `Alt` + letter/digit — `M-v`, `M-h`, `M-1` … |
| **GlazeWM** | `Alt+Ctrl+…`, `Alt+Shift+…`, `Alt`+arrows, `Alt+Enter` |

(In GlazeWM's config file that Control modifier must be spelled `control`, not
`ctrl` — an unrecognised name is dropped silently, with no error anywhere.)

The reasoning is written up in the header comment of
`~/.glzr/glazewm/config.yaml` — read it before adding a GlazeWM binding, and
check `tmux list-keys -T root` first so you don't re-create the clash.

> Note: splitting the two Option keys (GlazeWM on `ralt`, tmux on `lalt`) does
> **not** work. GlazeWM's docs list `lalt`/`ralt` as valid modifiers and the
> config parses cleanly, but its macOS build ignores the distinction and fires
> on both keys. Don't retry that.

To confirm whether a key is being swallowed before the terminal sees it, open a
shell **outside** tmux and run `cat -v`, then press the key:

| Output | Meaning |
|---|---|
| `^[v` | The key arrives fine — the problem is inside tmux |
| `√` | Your terminal is composing glyphs instead of sending Meta (see above) |
| nothing at all | A global hotkey app is eating it |

If it is the third case, the culprit is whatever else is running: check GlazeWM's
config first, then any other hotkey app (`AltTab`, Karabiner,
Hammerspoon). Whichever app grabs the key wins — rebind it there, not in tmux.

**tmux prints an error about `tpm/tpm` when it starts.**
TPM is not installed. See Part 1, Step 1.

**`prefix + I` does nothing.**
Same cause. Also check you pressed *capital* `I`.

**The terminal seems frozen after I pressed something.**
Press `Ctrl-q`. (See the `Ctrl-s` note in Part 1, Step 3.)

**Colors look wrong, or nvim looks washed out.**
You are probably running tmux from a terminal that does not advertise true
color. The config sets `default-terminal "tmux-256color"` and forces `Tc`; if
you launched from a bare `TERM=xterm`, quit tmux fully (`tmux kill-server`) and
restart it from WezTerm.

**I edited `~/.config/tmux/tmux.conf` and my change disappeared.**
chezmoi overwrote it. Edit via `chezmoi edit ~/.config/tmux/tmux.conf`, then
`chezmoi apply`. See Part 1, Step 9.

**I want to see what a key is actually bound to.**
`prefix + ?`, then `/` to search. Or from a shell: `tmux list-keys | grep M-h`.

**An agent is running but `prefix + u` does not list it.**
It has not reported in. Most often it was started before its hooks were
installed — restart it. Otherwise look at what every pane holds, from any
shell:

```sh
tmux list-panes -a -F '#{session_name}:#{window_index}.#{pane_index}  #{pane_current_command}  agent: #{@hatch}  run: #{@hatch_run}'
```

The `agent:` column is the record of an agent,
`agent|state|seen|session|command`. Empty on the agent's pane means its hooks
never ran (an agent outside tmux has nowhere to report). A record whose last
field differs from the pane's command is stale — the agent that wrote it is
gone — and is hidden on purpose.

The `run:` column is the record of a [factory run](#factory-runs), in the same
form. Its first field is `claude-factory`, and its session field is empty. Only
the Event log of a run that `claude_factory_run` started has this record. The
picker uses it when the `agent:` column is empty.

**Progress or Live is gone from the dashboard of a factory run.**
Run `claude_factory_dashboard <plan>`. It opens each one that is missing. Then
go to the session with `M-s` or `tmux attach`. See
[Factory runs](#factory-runs).

---

## A note on what is *not* bound

The config deliberately leaves `Ctrl-j` and `Ctrl-k` alone. Many tmux setups
bind them prefix-lessly for pane movement, which quietly breaks `Ctrl-j`/`Ctrl-k`
navigation in nvim, `^J` accept-line in zsh, and `Ctrl-j` newline in Claude Code
— the keystroke is swallowed by tmux before the program ever sees it. That is
why pane movement here lives on `M-hjkl` instead.

Similarly, `Ctrl-h/j/k/l` inside a pane goes straight through to whatever is
running. In nvim that moves between *nvim's* splits. So the rule is simple:

> **`Ctrl` + `hjkl` moves inside nvim. `Alt` + `hjkl` moves between tmux panes.**

Two layers, no overlap, nothing to guess.

---

## The 12 keys that matter

If you only memorise one block, memorise this one. Everything else you can look
up with `prefix + ?`.

```
M-v / M-b     split below / right
M-h j k l     move between panes
M-z           zoom pane
M-x           kill pane
M-c           new window
M-1 … M-9     jump to window
M-d           detach
M-s           switch session
M-m           scroll / copy mode  (v select, y copy, q quit)
M-w           scratch popup
prefix + r    reload config
prefix + ?    every keybinding
```
