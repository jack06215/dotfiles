# shellcheck shell=bash
alias termuxcfg='termux_config'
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

# shellcheck disable=SC1091
source "$ZDOTDIR/src/gum.zsh"

# The termux.properties values that termux_config switches, keyed by the name
# that the state file and dot_termux/termux.properties.tmpl both use, as
#   <label>|<choice,choice,...>|<default>
#
# The default must match what the template renders when the state file has no
# entry for the setting, because that is what a new phone gets.
#
# The bar's visibility and its layout are two settings, so that `extraKeys
# toggle` can hide the bar and show it again without losing the layout.
typeset -gA _TERMUX_SETTINGS=(
  extraKeys "Extra keys row|on,off|on"
  extraKeysLayout "Extra keys layout|vim,tmux,minimal|vim"
  extraKeysHeight "Extra keys height|small,normal,large|normal"
  backKey "Back key|back,escape|back"
  volumeKeys "Volume keys|virtual,volume|virtual"
  keyboardToggle "Keyboard toggle|show/hide,enable/disable|show/hide"
  bell "Bell|vibrate,ignore|vibrate"
  theme "Colour theme|mocha,latte|mocha"
  charInput "Char-based input|off,on|off"
  externalApps "Allow external apps|off,on|off"
)

# A zsh hash has no order of its own, so the menu takes its order from here.
_TERMUX_ORDER=(
  extraKeys extraKeysLayout extraKeysHeight
  backKey volumeKeys keyboardToggle
  bell theme charInput externalApps
)

# .chezmoitemplates/termuxState reads the same path.
_TERMUX_STATE_FILE="$HOME/.local/state/termux/config.json"

# The files that chezmoi renders from the state file. Every change applies
# all of them, so a setting does not need to record which file it is in.
_TERMUX_TARGETS=(
  "$HOME/.termux/termux.properties"
  "$HOME/.termux/colors.properties"
)

function _termux_field() {
  local key="$1" name="$2"
  local label choices default

  ((${+_TERMUX_SETTINGS[$key]})) || return 1
  IFS='|' read -r label choices default <<< "${_TERMUX_SETTINGS[$key]}"

  case "$name" in
    label) print -r -- "$label" ;;
    choices) print -r -- "$choices" ;;
    default) print -r -- "$default" ;;
    *) return 1 ;;
  esac
}

function _termux_get() {
  local key="$1" value

  if [[ -r "$_TERMUX_STATE_FILE" ]]; then
    value=$(jq -r --arg k "$key" '.[$k] // empty' "$_TERMUX_STATE_FILE" 2> /dev/null)
    if [[ -n "$value" ]]; then
      print -r -- "$value"
      return 0
    fi
  fi

  _termux_field "$key" default
}

function _termux_set() {
  local key="$1" value="$2" file="$_TERMUX_STATE_FILE" tmp rc

  mkdir -p "${file:h}" || return 1
  tmp=$(mktemp "${file:h}/.config.XXXXXX") || return 1

  if [[ -r "$file" ]]; then
    jq --arg k "$key" --arg v "$value" '.[$k] = $v' "$file" > "$tmp"
  else
    jq -n --arg k "$key" --arg v "$value" '{($k): $v}' > "$tmp"
  fi
  rc=$?

  if ((rc != 0)); then
    rm -f "$tmp"
    echo "termux_config: failed to write $file" >&2
    return 1
  fi

  mv -f "$tmp" "$file"
}

# The targets are chezmoi templates that read the state file, so chezmoi
# renders them and this function does not edit them in place. An edit in place
# would show in `chezmoi diff`, and the next `chezmoi apply` would undo it.
#
# chezmoi runs outside the spinner because it asks before it overwrites a
# file that was edited by hand, and the spinner would hide that question.
function _termux_apply() {
  chezmoi apply "${_TERMUX_TARGETS[@]}" || return 1
  _gum_spin "Reloading Termux settings" termux-reload-settings
}

function _termux_set_and_apply() {
  local key="$1" value="$2" previous
  previous=$(_termux_get "$key")

  _termux_set "$key" "$value" || return 1

  _termux_apply && return 0

  _termux_set "$key" "$previous" && _termux_apply > /dev/null 2>&1
  echo "termux_config: apply failed, restored $key=$previous" >&2
  return 1
}

# termux_config                         pick a setting, then its value
# termux_config extraKeysLayout         pick a value for extraKeysLayout
# termux_config extraKeysLayout tmux    set it directly
# termux_config backKey toggle          flip a setting that has two values
function termux_config() {
  _check_gum_cmd || return 1

  local cmd
  for cmd in jq chezmoi termux-reload-settings; do
    command -v "$cmd" > /dev/null 2>&1 || {
      echo "termux_config: $cmd not found" >&2
      return 127
    }
  done

  local key="${1:-}" value="${2:-}" k label current
  local -a menu choices

  if [[ -z "$key" ]]; then
    for k in "${_TERMUX_ORDER[@]}"; do
      menu+=("$(printf '%-16s %-20s %s' "$k" "$(_termux_field "$k" label)" "$(_termux_get "$k")")")
    done
    key=$(printf '%s\n' "${menu[@]}" \
      | gum choose --select-if-one --height=$((${#menu} + 2)) \
        --header="Which Termux setting?") || return 1
    key="${key%% *}"
  fi

  ((${+_TERMUX_SETTINGS[$key]})) || {
    echo "termux_config: unknown setting '$key'. Known settings:" >&2
    printf '  %s\n' "${(@ko)_TERMUX_SETTINGS}" >&2
    return 2
  }

  label=$(_termux_field "$key" label)
  current=$(_termux_get "$key")
  choices=(${(s:,:)$(_termux_field "$key" choices)})

  case "$value" in
    "")
      value=$(print -rl -- "${choices[@]}" \
        | gum choose --header="${label}: ${current}" --selected="$current") || return 1
      ;;
    toggle)
      if ((${#choices} != 2)); then
        echo "termux_config: '$key' does not have exactly two values, so it cannot toggle" >&2
        return 2
      fi
      if [[ "$current" == "${choices[1]}" ]]; then
        value="${choices[2]}"
      else
        value="${choices[1]}"
      fi
      ;;
  esac

  ((${choices[(Ie)$value]})) || {
    local valid="${(j:, :)choices}"
    ((${#choices} == 2)) && valid+=", toggle"
    echo "termux_config: '$value' is not one of: $valid" >&2
    return 2
  }

  if [[ "$value" == "$current" ]]; then
    gum log --level info "unchanged" "$label" "$value"
    return 0
  fi

  _termux_set_and_apply "$key" "$value" || return 1
  gum log --level info "saved" "$label" "$value"

  case "$key=$value" in
    extraKeysLayout=* | extraKeysHeight=*)
      if [[ "$(_termux_get extraKeys)" == off ]]; then
        gum log --level warn "the extra keys row is off; run: termux_config extraKeys on"
      fi
      ;;
    externalApps=on)
      gum log --level warn "apps granted Termux's RUN_COMMAND permission can now run commands here"
      ;;
  esac
}
