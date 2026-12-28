# shellcheck shell=bash
# shellcheck disable=SC1091
#
# Shell shortcuts for tmux. The config itself is in ~/.config/tmux.

source "$ZDOTDIR/src/gum.zsh"

# work [name]
#
# Opens the opal layout (editor above logs and shell) in a new tmux window, and
# asks for the window's name when none is given. Enter on an empty prompt takes
# the current directory's name; Esc opens nothing. editor and shell start in the
# current directory, logs at the root of its git repository.
#
# Outside tmux, the layout opens as a session of that name instead.
function work() {
  local name="${1:-}"

  if [[ -z "$name" ]]; then
    _check_gum_cmd || return 1
    name=$(gum input --header="Name of the window." \
      --placeholder="${PWD:t}") || return
  fi

  "$HOME/.config/tmux/dev-workspace.sh" --window "$name" "$PWD"
}

# workpick
#
# Picks a git repository that zoxide knows, the one you visit most first, and
# opens the layout of `work` there, with the name of the folder. If this tmux
# session already has a layout for that folder, it goes to that window instead
# of opening a second one.
#
# Esc in the picker returns 0, because the tmux menu (prefix + Space, o) runs
# this in a popup that stays open after a failure.
function workpick() {
  local cmd
  for cmd in zoxide fzf; do
    command -v "$cmd" > /dev/null 2>&1 || {
      echo "workpick requires '$cmd' to be installed." >&2
      return 1
    }
  done

  # In a linked worktree, .git is a file, so -e and not -d.
  local dir
  dir=$(zoxide query --list \
    | while IFS= read -r dir; do
      [[ -e "$dir/.git" ]] && printf '%s\n' "$dir"
    done \
    | fzf --prompt="Project > ") || return 0

  # dev-workspace.sh sets @opal_panes on each window that it builds.
  local win start panes
  if [[ -n "${TMUX:-}" ]]; then
    while IFS=$'\t' read -r win start panes; do
      if [[ "$start" == "$dir" && -n "$panes" ]]; then
        tmux select-window -t "$win"
        return
      fi
    done < <(tmux list-windows \
      -F $'#{window_id}\t#{pane_start_path}\t#{@opal_panes}')
  fi

  "$HOME/.config/tmux/dev-workspace.sh" --window "${dir:t}" "$dir"
}
