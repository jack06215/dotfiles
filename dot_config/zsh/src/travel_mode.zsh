# shellcheck shell=bash
#
# travel_mode turns this Mac into a Tailscale exit node, so that your other
# devices reach the internet through your home connection while you are away.
# travel_mode.ps1 in the PowerShell MyModule does the same on Windows. Keep the
# two in step. .chezmoiignore keeps this file off the company Mac.

# Holds the sleep timer that `travel_mode on` replaced, in minutes. The file
# exists only while travel mode is on.
_TRAVEL_MODE_STATE="${XDG_STATE_HOME:-$HOME/.local/state}/travel_mode/ac_sleep"

# Calls the binary in the app because /usr/local/bin/tailscale exists only after
# a manual step in the app's settings. The variable stops the binary from
# opening the app instead of running the command.
function _travel_mode_tailscale() {
  TAILSCALE_BE_CLI=1 /Applications/Tailscale.app/Contents/MacOS/Tailscale "$@"
}

# Installs and starts the Tailscale app. The cask and not the `tailscale`
# formula, because on macOS the formula's daemon can offer an exit node but
# cannot use one.
function _travel_mode_install() {
  if [[ ! -d /Applications/Tailscale.app ]]; then
    brew install --cask tailscale-app || return
  fi
  _travel_mode_tailscale status --json &> /dev/null && return 0

  echo 'Starting Tailscale. Allow its system extension and VPN configuration.'
  command open -a Tailscale || return
  local try
  for ((try = 0; try < 60; try++)); do
    sleep 5
    _travel_mode_tailscale status --json &> /dev/null && return 0
  done
  echo 'travel_mode: Tailscale did not start. Finish its setup, then retry.' >&2
  return 1
}

# Prints the sleep timer for AC power, in minutes.
function _travel_mode_ac_sleep() {
  pmset -g custom \
    | awk '/^[^ ]/ { ac = /^AC Power/ } ac && $1 == "sleep" { print $2 }'
}

function _travel_mode_on() {
  _travel_mode_install || return
  _travel_mode_tailscale set --advertise-exit-node || return
  _travel_mode_tailscale up || return

  # Only the first `on` saves the timer. A second one would save the 0 that the
  # first one set.
  if [[ ! -f "$_TRAVEL_MODE_STATE" ]]; then
    local minutes
    minutes=$(_travel_mode_ac_sleep)
    if [[ ! "$minutes" =~ ^[0-9]+$ ]]; then
      echo 'travel_mode: cannot read the sleep timer from pmset.' >&2
      return 1
    fi
    mkdir -p "$(dirname "$_TRAVEL_MODE_STATE")" || return
    echo "$minutes" > "$_TRAVEL_MODE_STATE" || return
  fi
  sudo pmset -c sleep 0 || return

  # The control server needs a moment to confirm the exit node.
  sleep 3
  _travel_mode_status
  echo 'Keep this Mac plugged in, with the lid open.'
}

# Restores the sleep timer even if Tailscale fails or is no longer installed.
function _travel_mode_off() {
  local failed=0
  _travel_mode_tailscale set --advertise-exit-node=false || failed=1
  if [[ -f "$_TRAVEL_MODE_STATE" ]]; then
    sudo pmset -c sleep "$(< "$_TRAVEL_MODE_STATE")" \
      && command rm -f "$_TRAVEL_MODE_STATE" || failed=1
  fi
  _travel_mode_status
  return "$failed"
}

function _travel_mode_status() {
  local mode=off json
  [[ -f "$_TRAVEL_MODE_STATE" ]] && mode=on
  echo "Travel mode: $mode"
  echo "AC sleep:    $(_travel_mode_ac_sleep) min (0 = never)"

  if ! json=$(_travel_mode_tailscale status --json 2> /dev/null); then
    echo 'Tailscale:   not running'
    return 0
  fi
  jq -r --arg mode "$mode" '
    "Tailscale:   \(.BackendState) as \(.Self.HostName)",
    if .Self.ExitNodeOption then "Exit node:   approved"
    elif $mode == "on" then "Exit node:   NOT APPROVED. Approve it on the page below."
    else "Exit node:   off" end,
    if .Self.KeyExpiry then "Key expiry:  \(.Self.KeyExpiry[:10]). Disable it on the page below."
    else "Key expiry:  never" end,
    "Admin page:  https://login.tailscale.com/admin/machines"
  ' <<< "$json"
}

# travel_mode [on|off|status]
#
# on       Installs Tailscale if it is missing, offers this Mac as an exit node
#          and stops it from sleeping on AC power.
# off      Withdraws the exit node and restores the sleep timer. Tailscale stays
#          connected.
# status   Shows whether the exit node is ready. This is the default.
function travel_mode() {
  case "${1:-status}" in
    on) _travel_mode_on ;;
    off) _travel_mode_off ;;
    status) _travel_mode_status ;;
    *)
      echo 'usage: travel_mode [on|off|status]' >&2
      return 2
      ;;
  esac
}
