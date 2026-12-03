# shellcheck shell=bash

# Shared functions call macOS's `open` (ghpr_fzf_checks_open in gh.zsh, for
# example), and Termux has no command by that name. termux-open hands a file or
# URL to the Android app registered for it; --chooser shows the app picker.
#
# A function, not an alias: zsh expands aliases when it parses a function body,
# and gh.zsh is parsed before this file, so an alias would not reach its calls.
function open() {
  termux-open "$@"
}
