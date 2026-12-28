#!/usr/bin/env bash
# Create (or re-attach to) the tmux session "main": one window with one shell.
# The first WezTerm tab runs this. To open the editor, logs and shell layout in
# it, run the zsh function `work`, which goes through dev-workspace.sh.
#
# Usage:
#   main-session.sh
#   main-session.sh --attached
#
#   --attached attaches nothing; it exits 0 if a client already has the session
#   attached, 1 if not. wezterm.lua asks before it opens the session, so a
#   second WezTerm window does not attach as well and resize the first one.

set -eu

readonly SESSION=main

if [[ "${1:-}" == --attached ]]; then
  # "=name" is an exact match; a bare name also matches as a prefix.
  if [[ -n "$(tmux list-clients -t "=${SESSION}" 2> /dev/null)" ]]; then
    exit 0
  fi
  exit 1
fi

if ! command -v tmux > /dev/null 2>&1; then
  echo "main-session.sh: tmux is not installed or not on PATH" >&2
  # Drop to a shell rather than let the tab close at once with no clue why.
  exec "${SHELL:-/bin/sh}"
fi

exec tmux new-session -A -s "${SESSION}"
