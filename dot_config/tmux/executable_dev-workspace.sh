#!/bin/sh
# Open the "opal" coding layout: a full-width editor over a strip of logs and
# shell. The zsh function `work` (dot_config/zsh/src/tmux.zsh) asks for a name
# and runs this with --window.
#
#   +-------------------------------------------+
#   |                                           |
#   |                 1 editor                  |
#   |                100% x 85%                 |
#   |                                           |
#   +---------------------+---------------------+
#   |       2 logs        |       3 shell       |  <- full width, 15% tall
#   |                     |                     |
#   +---------------------+---------------------+
#
# Usage:
#   dev-workspace.sh --window [name] [directory]
#   dev-workspace.sh [-r] [name] [directory]
#
#   --window opens the layout as a new window of the tmux session it runs in.
#   Outside tmux there is no session to add a window to, so it does the same as
#   the second form.
#
#   Without --window, the layout gets a session of its own. Running it again
#   re-attaches instead of rebuilding, so the panes and whatever is running in
#   them survive detaching, closing the terminal tab, and quitting WezTerm
#   entirely. -r rebuilds: it kills an existing session of that name first, so a
#   change to the pane *structure* below takes effect. Sizes do not need it —
#   see the hook.
#
#   The name defaults to the directory's name, and the directory to the current
#   one. editor and shell open in that directory. logs opens at the root of its
#   git repository, or in the same directory outside a repository.
#
# Optional auto-start commands (empty by default — panes are plain shells):
#   TMUX_WS_EDITOR=nvim   TMUX_WS_SHELL=...
#   TMUX_WS_LOGS='...'
#
# Sizes: the strip is 15% of the height and spans the full width, and the editor
# takes everything above it. Inside the strip, logs and shell each take half of
# the width.
#
# WHY THE SIZES ARE RE-APPLIED ON EVERY RESIZE (relayout + set-hook, below):
# splitting at build time is not enough. When the terminal changes size, tmux
# *scales* the finished layout rather than re-deriving it, and the result is
# proportionally wrong in a way no amount of care in the splits can prevent:
# the 5-line floor of the strip is 21% of a 24-line window, so after scaling
# the strip of a 94-line window is about 20 lines tall instead of 14 (15%).
# Re-deriving on window-resized fixes that, and also means moving between a
# laptop screen and an external monitor re-normalizes instead of accumulating
# drift. The hook is on the window, not on the session, because one session can
# hold several of these windows and tmux resizes a window in the background only
# when you switch to it.

set -eu

# Absolute path to this file, so the tmux hook can re-invoke it later from a
# working directory that has nothing to do with where it was launched from.
self=$0
case "$self" in
  /*) ;;
  *) self=$(cd "$(dirname "$self")" && pwd)/$(basename "$self") ;;
esac

if ! command -v tmux > /dev/null 2>&1; then
  echo "dev-workspace.sh: tmux is not installed or not on PATH" >&2
  exit 1
fi

# Re-derive every pane size from the window's *current* size. Idempotent, so it
# is safe to run on every resize.
relayout() {
  win=$1

  # Pane ids are recorded at build time rather than looked up by title: a shell
  # prompt that sets the terminal title overwrites pane_title, and then a
  # title-based lookup silently resizes nothing.
  ids=$(tmux show-option -w -qv -t "$win" @opal_panes 2> /dev/null) || return 0
  [ -n "$ids" ] || return 0

  size=$(tmux display-message -p -t "$win" '#{window_width} #{window_height}' 2> /dev/null) || return 0
  w=${size%% *}
  h=${size##* }
  case "$w$h" in '' | *[!0-9]*) return 0 ;; esac
  # Below this there is no arrangement worth forcing; leave tmux's own alone.
  [ "$w" -ge 60 ] && [ "$h" -ge 20 ] || return 0

  bottom_h=$((h * 15 / 100))
  [ "$bottom_h" -ge 5 ] || bottom_h=5

  # -2 for the border above the strip plus the editor's own pane-border-status
  # title row.
  editor_h=$((h - bottom_h - 2))

  set -- $ids
  # $1 editor  $2 logs  $3 shell
  # A session built with a different layout records a different number of ids;
  # leave it alone until it is rebuilt with -r.
  [ $# -eq 3 ] || return 0

  tmux resize-pane -t "$1" -y "$editor_h"
  # -1 for the border between logs and shell.
  tmux resize-pane -t "$2" -x $(((w - 1) / 2))
}

# Hook entry point. Kept before the interactive path so it never tries to attach.
if [ "${1:-}" = "--relayout" ]; then
  relayout "${2:?dev-workspace.sh --relayout needs a window target}"
  exit 0
fi

rebuild=0
window=0
case "${1:-}" in
  -r | --rebuild)
    rebuild=1
    shift
    ;;
  --window)
    window=1
    shift
    ;;
esac

start_dir=${2:-$PWD}
logs_dir=$(git -C "$start_dir" rev-parse --show-toplevel 2> /dev/null) ||
  logs_dir=$start_dir
session=${1:-${start_dir##*/}}
# tmux treats "." and ":" as separators inside target specifiers, so a session
# named after a directory like "my.project" becomes unaddressable -- even the
# exact-match form `-t "=my.project"` is read as pane "project" of session "my"
# and fails with "can't find pane: project". Fold them (and spaces) out of the
# *identifier*, but keep the original around for the status bar: it is the only
# copy of what you actually named the thing. See @display_name near the attach.
display_name=$session
session=$(printf '%s' "$session" | tr ' .:' '___')
[ -n "$session" ] || session=dev

# tmux expands formats in a window name, so "#S" in one would turn into the
# session's name. "##" is a literal "#".
window_name=$(printf '%s' "$display_name" | sed 's/#/##/g')

autostart() {
  [ -n "$2" ] || return 0
  tmux send-keys -t "$1" "$2" C-m
}

# Turn the window of pane $1 into the layout. That pane becomes the editor and
# ends up focused. Leaves the window's id in $win.
build_layout() {
  editor=$1
  win=$(tmux display-message -p -t "$editor" '#{window_id}')

  # A split that fails for want of space would otherwise leave a half-built
  # window behind. Killing a session's only window ends the session too, which
  # a later run would else cheerfully re-attach to.
  trap 'tmux kill-window -t "$win" 2> /dev/null || true' EXIT

  # -P -F prints each new pane's id so every split targets an exact pane
  # instead of depending on which one happens to be active.
  #
  # The strip is split off the untouched window first, so it runs the full
  # width; shell then divides only the strip.
  logs=$(tmux split-window -t "$editor" -v -c "$logs_dir" -P -F '#{pane_id}')
  shell=$(tmux split-window -t "$logs" -h -c "$start_dir" -P -F '#{pane_id}')

  trap - EXIT

  tmux set-option -w -t "$win" pane-border-status top
  tmux set-option -w -t "$win" pane-border-format ' #P #{pane_title} '
  tmux set-option -w -t "$win" @opal_panes "$editor $logs $shell"

  tmux select-pane -t "$logs" -T logs
  tmux select-pane -t "$shell" -T shell

  # Quoted so a path with spaces survives tmux's own parsing of the hook body.
  tmux set-hook -w -t "$win" window-resized \
    "run-shell -b \"'$self' --relayout '$win'\""
  relayout "$win"

  autostart "$logs" "${TMUX_WS_LOGS:-}"
  autostart "$shell" "${TMUX_WS_SHELL:-}"
  autostart "$editor" "${TMUX_WS_EDITOR:-}"

  tmux select-pane -t "$editor" -T editor
  # `select-pane -T` only sets the title, it does not move focus, so this
  # second call is what actually lands you in the editor rather than in shell
  # (the last pane split, which tmux leaves active).
  tmux select-pane -t "$editor"
}

if [ "$window" -eq 1 ] && [ -n "${TMUX:-}" ]; then
  # -d, then select-window: you only see the finished layout.
  pane=$(tmux new-window -d -n "$window_name" -c "$start_dir" \
    -P -F '#{pane_id}')
  build_layout "$pane"
  tmux select-window -t "$win"
  exit 0
fi

# Kill before the has-session check, so the build path below runs. Anything
# still running in the old panes dies with it, which is why this is opt-in.
[ "$rebuild" -eq 0 ] || tmux kill-session -t "=$session" 2> /dev/null || true

# "=name" is an exact match. Without it tmux accepts a prefix, so an existing
# "dotfiles-old" would satisfy the check and this would attach to the wrong one.
if ! tmux has-session -t "=$session" 2> /dev/null; then
  # A best guess only: the terminal can still change size before the attach
  # below, and the hook then gets the proportions right.
  cols=$(tput cols 2> /dev/null || echo 200)
  lines=$(tput lines 2> /dev/null || echo 50)

  pane=$(tmux new-session -d -s "$session" -n "$window_name" -c "$start_dir" \
    -x "$cols" -y "$lines" -P -F '#{pane_id}')
  build_layout "$pane"
fi

# Hand the unfolded name to the status bar. tmux-powerline's session segment
# reads @display_name and falls back to #S when it is unset (see
# tmux-powerline/config.sh), so this is set only when folding actually changed
# something -- an ordinary session keeps showing plain #S and `show-options`
# stays quiet. Done on every run rather than only at build time, so a session
# created before this existed picks the name up on its next attach.
#
# The trailing ":" is not a typo. set-option takes a *target-pane*, not a
# target-session, so "=$session" alone is rejected with "no such session" even
# though has-session above accepts exactly that string; "=$session:" names the
# session's current pane and keeps the "=" exact match.
[ "$display_name" = "$session" ] ||
  tmux set-option -t "=$session:" @display_name "$display_name"

exec tmux attach-session -t "=$session"
