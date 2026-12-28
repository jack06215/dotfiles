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
