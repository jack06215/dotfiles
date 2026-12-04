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

# macOS's caffeinate by name. Without a wake lock, Android lets the CPU sleep
# while the screen is off, which pauses or kills a long build or an agent
# session in Termux. `caffeinate cmd args...` holds the lock while cmd runs,
# `caffeinate -t secs` holds it for that long, and `caffeinate` alone holds it
# until Ctrl-C. macOS's assertion flags (-d -i -m -s -u) are accepted and
# ignored, because Android has only one kind of wake lock.
#
# The wake lock is one switch for the whole Termux app, not one for each
# caller. So each caffeinate records its pid under $TMPDIR/caffeinate, and only
# the last live one releases the lock. A lock taken from the Termux
# notification is not recorded there, so caffeinate releases that one too.
function caffeinate() {
  local seconds=""
  while [[ $1 == -* ]]; do
    case $1 in
      -t) seconds=$2; shift 2 ;;
      --) shift; break ;;
      -[dimsu]*) shift ;;
      *) print -u2 "caffeinate: unsupported option $1"; return 2 ;;
    esac
  done

  # $$ is the parent shell's pid inside `caffeinate cmd &`; sysparams has the
  # pid of the process that actually holds the lock.
  zmodload -F zsh/system p:sysparams
  local dir="${TMPDIR:-$PREFIX/tmp}/caffeinate" pid=$sysparams[pid]
  mkdir -p "$dir" && : >"$dir/$pid"
  termux-wake-lock
  {
    if (($#)); then
      "$@"
    elif [[ -n $seconds ]]; then
      sleep "$seconds"
    else
      print "Holding the Termux wake lock. Press Ctrl-C to release it."
      sleep infinity
    fi
  } always {
    rm -f "$dir/$pid"
    local f others=0
    for f in "$dir"/*(N); do
      if kill -0 "${f:t}" 2>/dev/null; then others=1; else rm -f "$f"; fi
    done
    ((others)) || termux-wake-unlock
  }
}
