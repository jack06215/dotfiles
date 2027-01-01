#!/usr/bin/env zsh
# Tests for claude_factory_run and claude_factory_dashboard in
# dot_config/zsh/src/claude.zsh.tmpl with a real tmux: where a client goes when
# the session of a run closes, which session the printed kill-session command
# stops, and where the panes and the focus are after a closed view comes back.
# The driver, its views, the notification and caffeinate are stubs.
#
#   zsh tools/claude-test/test_claude_factory_tmux.zsh
#
# It uses two private tmux servers, and never the server of the user. The inner
# server stands for the tmux of the user. The outer server stands for the
# terminal: its pane holds a client of the inner server, and send-keys to that
# pane is the typing of the user.
#
# Without a tmux of version 3.6 or newer, or where no server can start, such as
# in a sandbox, it prints a line that starts with "skip " and passes.
#
# The scratch folder stays in $TMPDIR, so that you can look at the output of
# each case. The script prints its path.

emulate -R zsh
setopt typeset_silent no_bg_nice extended_glob

# With these, tmux would reach the server of the user.
unset TMUX TMUX_PANE

# The git config of the user can turn on core.fsmonitor. git then starts a
# daemon for the scratch repository, which stays after the test.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid \
  GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

typeset repo=${0:A:h:h:h}
typeset real_tmux=${commands[tmux]} real_home=$HOME
integer failures=0 total=0

# A pane: its id, 1 when it has the focus, 1 when it is dead, its left edge, top
# edge, width and height, and its view, which the Event log does not have.
typeset pane_format='#{pane_id} #{pane_active} #{pane_dead}'
pane_format+=' #{pane_left} #{pane_top} #{pane_width} #{pane_height}'
pane_format+=' #{@factory_view}'

# The folder of the two sockets. It is empty before the folder exists and after
# cleanup has removed it.
typeset sockets=''
# The process ids of the two servers, and of the last display-popup command.
typeset inner_pid='' outer_pid='' popup_pid=''

# assert <description> <command> [<argument>...]
function assert() {
  total+=1
  if "${(@)argv[2,-1]}"; then
    print -r -- "ok    $1"
  else
    failures+=1
    print -r -- "FAIL  $1"
  fi
}

# wait_until <command> [<argument>...]: waits until the command succeeds. Fails
# after some seconds.
function wait_until() {
  local -i tries=0
  until "$@"; do
    ((tries++ < 150)) || return 1
    sleep 0.05
  done
}

# outer_tmux <argument>...: runs a command of the outer server. The script tmux
# in $scratch/bin does the same for the inner server.
function outer_tmux() {
  "$real_tmux" -f /dev/null -S "$sockets/outer" "$@"
}

# server_gone <socket> <process id>: the server has ended. Its process can stay
# for a moment after it stops to answer.
function server_gone() {
  ! "$real_tmux" -f /dev/null -S "$1" list-sessions >/dev/null 2>&1 &&
    { [[ -z $2 ]] || ! kill -0 "$2" 2>/dev/null; }
}

# stop_servers: stops the two private servers, and waits until they are gone.
function stop_servers() {
  local socket
  for socket in "$sockets/outer" "$sockets/inner"; do
    "$real_tmux" -f /dev/null -S "$socket" kill-server 2>/dev/null
  done
  wait_until server_gone "$sockets/outer" "$outer_pid" &&
    wait_until server_gone "$sockets/inner" "$inner_pid" || return 1
  outer_pid='' inner_pid=''
  # The command ends with its server.
  if [[ -n $popup_pid ]]; then
    kill "$popup_pid" 2>/dev/null
    wait "$popup_pid" 2>/dev/null
    popup_pid=''
  fi
  return 0
}

# cleanup: stops the servers, and only then removes the folder of their sockets.
# A second call does nothing.
function cleanup() {
  [[ $sockets == /tmp/cfrt.* ]] || return 0
  if ! stop_servers; then
    print -ru2 -- "A tmux server of this test still runs, see $sockets"
    return 1
  fi
  rm -rf -- "$sockets"
  sockets=''
}

# skip <reason>: ends the test without a failure.
function skip() {
  cleanup
  print -r -- "skip ${1//$'\n'/ }"
  print -r -- '1 of 1 assertions passed.'
  exit 0
}

trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

[[ -n $real_tmux ]] || skip 'tmux not found'
typeset version
version=$("$real_tmux" -V 2>&1)
if [[ $version != (#b)*[^0-9]([0-9]##).([0-9]##)* ]] ||
  ((match[1] < 3 || (match[1] == 3 && match[2] < 6))); then
  skip "tmux 3.6 or newer is needed, and this is: $version"
fi
# The path of a socket must be short, so the folder is not in $TMPDIR.
sockets=$(mktemp -d /tmp/cfrt.XXXXXX 2>/dev/null) ||
  skip 'no folder for the sockets can be made in /tmp'
export TMUX_TMPDIR=$sockets

typeset scratch
scratch=$(mktemp -d "${TMPDIR:-/tmp}/claude_factory_tmux-test.XXXXXX") || exit 1
scratch=${scratch:A}
print -r -- "Scratch folder: $scratch"

mkdir -p -- "$scratch/bin" "$scratch/home" "$scratch/zdotdir/src" \
  "$scratch/cases" "$scratch/tmp" "$scratch/repo" "$scratch/runner" || exit 1
# The launcher puts the result file of the driver there.
export TMPDIR=$scratch/tmp

# chezmoi needs the real HOME, for its config.
typeset lib=$scratch/claude.zsh
chezmoi execute-template \
  --override-data '{"myComputer":{"isCompanyMachine":false}}' \
  --file "$repo/dot_config/zsh/src/claude.zsh.tmpl" >"$lib" || exit 1
source -- "$lib" || exit 1

export HOME=$scratch/home ZDOTDIR=$scratch/zdotdir SHELL=${commands[zsh]}

# Each plain tmux, of the launcher, of its panes and of its hook, runs this
# script. TMUX_TMPDIR alone is not enough: tmux uses the default folder of the
# user when that folder is gone.
cat >"$scratch/bin/tmux" <<EOF
#!/bin/sh
exec ${(qq)real_tmux} -f /dev/null -S ${(qq)sockets}/inner "\$@"
EOF

print -r -- '#!/bin/sh' >"$scratch/bin/caffeinate"

# The driver ends at once. The views stay, as the real ones.
cat >"$scratch/claude_factory" <<'EOF'
#!/usr/bin/env bash
case $1 in
  status) exit 0 ;;
  watch)
    echo 'stub watch'
    exec sleep 600
    ;;
esac
while (($# > 0)); do
  if [[ $1 == --result-file ]]; then
    echo 'Completed: 1 commit, $0.50. Nothing needs you.' >"$2"
  fi
  shift
done
echo 'stub report'
EOF
chmod +x "$scratch/claude_factory" "$scratch"/bin/* || exit 1

print -r -- 'function notify() { :; }' >"$scratch/zdotdir/src/notify.zsh"

function pycli_cmdline() {
  [[ $1 == claude_factory ]] || return 1
  print -r -- "${(q)scratch}/claude_factory ${(j: :)${(q)@[2,-1]}}"
}

path=("$scratch/bin" $path)
rehash
if [[ $(whence tmux) != "$scratch/bin/tmux" ]]; then
  print -ru2 -- 'A plain tmux would not reach the private server.'
  exit 1
fi

git init -q --initial-branch=work "$scratch/repo" || exit 1
git -C "$scratch/repo" commit -q --allow-empty -m seed || exit 1

# start_inner: starts the server that stands for the tmux of the user. home is
# the session that was active last.
function start_inner() {
  tmux new-session -d -s other -x 200 -y 50 -- sleep 600 &&
    tmux new-session -d -s home -x 200 -y 50 -- sleep 600 &&
    inner_pid=$(tmux display-message -p -t '=home:' '#{pid}')
}

# attach_terminal <session>: starts the server that stands for the terminal, and
# attaches it to a session of the inner server. Sets client to the name of that
# client. The pane stays when the client ends, as the shell of the user does.
function attach_terminal() {
  outer_tmux new-session -d -s terminal -x 200 -y 50 -- sh -c \
    'env -u TMUX -u TMUX_PANE TERM=screen "$1" attach-session -t "=$2"
      echo "The client ended with $?."
      exec sleep 600' sh "$scratch/bin/tmux" "$1" || return
  outer_pid=$(outer_tmux display-message -p -t '=terminal:' '#{pid}')
  wait_until read_client_on "$1" || return
  client=$found_client
}

# read_client_on <session>: sets found_client to the first client that is on the
# session. Fails when there is none.
function read_client_on() {
  local -a names
  names=(${(f)"$(tmux list-clients -t "=$1" -F '#{client_name}' \
    2>/dev/null)"})
  found_client=${names[1]}
  [[ -n $found_client ]]
}

# is_on <client> <session>: the client is there, and shows the session.
function is_on() {
  local -a lines
  lines=(${(f)"$(tmux list-clients -F '#{client_name} #{client_session}' \
    2>/dev/null)"})
  ((${lines[(Ie)$1 $2]} > 0))
}

# keeps_tmux <client>: the client has the flag from the hook.
function keeps_tmux() {
  local -a lines
  lines=(${(f)"$(tmux list-clients -F '#{client_name} ,#{client_flags},' \
    2>/dev/null)"})
  [[ -n ${(M)lines:#$1 *,no-detach-on-destroy,*} ]]
}

# has_no_flag <client>: the hook had the time to run, and gave the client no
# flag.
function has_no_flag() {
  sleep 1
  ! keeps_tmux "$1"
}

# client_gone <client>
function client_gone() {
  local -a names
  names=(${(f)"$(tmux list-clients -F '#{client_name}' 2>/dev/null)"})
  ((${names[(Ie)$1]} == 0))
}

# no_client: the inner server has no client, or has ended.
function no_client() {
  [[ -z $(tmux list-clients -F '#{client_name}' 2>/dev/null) ]]
}

# has_session <session>
function has_session() {
  tmux has-session -t "=$1" 2>/dev/null
}

# session_gone <session>
function session_gone() {
  ! has_session "$1"
}

# popup_ended: the display-popup command has ended, so the popup is closed.
function popup_ended() {
  ! kill -0 "$popup_pid" 2>/dev/null
}

# read_driver_pane: sets driver_pane to the pane Event log of the run.
function read_driver_pane() {
  local -a lines
  lines=(${(f)"$(tmux list-panes -t "=$run:" -F '#{pane_id} #{pane_title}' \
    2>/dev/null)"})
  driver_pane=${${(M)lines:#* Event log}[1]%% *}
  [[ -n $driver_pane ]]
}

# driver_waits: the pane of the driver shows that it waits for a key.
function driver_waits() {
  [[ $(tmux capture-pane -p -J -S - -t "$driver_pane" 2>/dev/null) == \
    *'starts a shell here'* ]]
}

# start_run: starts a run, and waits until its driver has ended and waits for a
# key. Sets run to its session, and driver_pane.
function start_run() {
  (cd -- "$scratch/repo" && claude_factory_run my-plan) \
    </dev/null >"$dir/launch.log" 2>&1 || return
  local -a names
  names=(${(f)"$(tmux list-sessions -F '#{session_name}')"})
  run=${${(M)names:#factory-*}[1]}
  [[ -n $run ]] && read_driver_pane && wait_until driver_waits || return
  # The stub can end before the launcher opens Live, which then takes the focus.
  tmux select-pane -t "$driver_pane" || return
  # The launcher drops the keys that come right after its text.
  sleep 0.5
}

# type_key <key>: types the key in the terminal.
function type_key() {
  outer_tmux send-keys -t '=terminal:' "$1"
}

# print_state: prints what tmux knows now. A session that is gone gives the
# error of tmux.
function print_state() {
  print -r -- '- clients:'
  tmux list-clients -F "#{client_name} is on #{client_session}, came from \
#{client_last_session}, flags #{client_flags}"
  print -r -- '- sessions:'
  tmux list-sessions
  print -r -- "- hooks of the run session $run:"
  tmux show-hooks -t "=$run:"
  print -r -- "- panes of the run session $run, as $pane_format:"
  tmux list-panes -t "=$run:" -F "$pane_format"
  print -r -- "- pane of the driver $driver_pane:"
  # Without its empty lines.
  print -rl -- ${(f)"$(tmux capture-pane -p -J -S - -t "$driver_pane" 2>&1)"}
  print -r -- '- terminal:'
  print -rl -- ${(f)"$(outer_tmux capture-pane -p -t '=terminal:' 2>&1)"}
}

# need <text> <command> [<argument>...]: waits until the command succeeds. If it
# does not, the text becomes the reason why the case failed.
function need() {
  wait_until "${(@)argv[2,-1]}" && return
  reason="not true after some seconds: $1"
  return 1
}

# save_state: keeps the state before the session of the run closes, for a case
# that fails later.
function save_state() {
  print_state >"$dir/before.log" 2>&1
}

# start_case: the set-up that most cases share. The terminal is on home, and a
# run waits for a key.
function start_case() {
  reason='the inner server did not start'
  has_session home || start_inner || return
  reason='the terminal did not attach to home'
  attach_terminal home || return
  reason='the run did not start, or its driver did not wait for a key'
  start_run || return
  reason=''
}

# switch_to_run: does what Enter in the M-s list does, and waits for the hook,
# which runs in the background.
function switch_to_run() {
  reason='switch-client failed'
  tmux switch-client -c "$client" -t "=$run" || return
  need 'the client is on the run' is_on "$client" "$run" &&
    need 'the hook gave the client its flag' keeps_tmux "$client" || return
  save_state
}

# stays_on_home: the run is closed, and the client went to home, where it came
# from, and not to other.
function stays_on_home() {
  need 'the session of the run is gone' session_gone "$run" &&
    need 'the client is on home' is_on "$client" home
}

function q_keeps_switched() {
  start_case && switch_to_run || return
  type_key q
  stays_on_home
}

function q_closes_popup() {
  local popup_client
  start_case || return
  # It ends when the popup closes.
  tmux display-popup -c "$client" -E -- env -u TMUX -u TMUX_PANE TERM=screen \
    "$scratch/bin/tmux" attach-session -t "=$run" \
    </dev/null >"$dir/popup.log" 2>&1 &
  popup_pid=$!
  need 'the popup is on the run' read_client_on "$run" || return
  popup_client=$found_client
  reason='the client in the popup got the flag'
  has_no_flag "$popup_client" || return
  save_state
  type_key q
  need 'the client in the popup is gone' client_gone "$popup_client" &&
    need 'the popup is closed' popup_ended &&
    stays_on_home
}

function term_keeps_switched() {
  local pid
  start_case && switch_to_run || return
  reason='the driver pane got no TERM'
  pid=$(tmux display-message -p -t "$driver_pane" '#{pane_pid}')
  [[ $pid == [0-9]## ]] && kill -TERM "$pid" || return
  stays_on_home
}

function kill_session_keeps_switched() {
  start_case && switch_to_run || return
  tmux kill-session -t "=$run"
  stays_on_home
}

# A condition of a tmux format takes the name 0 as false. tmux gives this name
# to its first session.
function q_keeps_switched_from_zero() {
  reason='the inner server did not start'
  start_inner && tmux new-session -d -s 0 -x 200 -y 50 -- sleep 600 || return
  reason='the terminal did not attach to 0'
  attach_terminal 0 || return
  reason='the run did not start, or its driver did not wait for a key'
  start_run && switch_to_run || return
  type_key q
  need 'the session of the run is gone' session_gone "$run" &&
    need 'the client is on 0' is_on "$client" 0
}

function q_keeps_switched_after_rename() {
  start_case || return
  reason='rename-session failed'
  tmux rename-session -t "=$run" renamed || return
  run=renamed
  switch_to_run || return
  type_key q
  stays_on_home
}

function q_detaches_attached() {
  reason='the inner server did not start'
  start_inner || return
  reason='the run did not start, or its driver did not wait for a key'
  start_run || return
  reason='the terminal did not attach to the run'
  attach_terminal "$run" || return
  reason='a client that only attached got the flag'
  has_no_flag "$client" || return
  save_state
  type_key q
  need 'the session of the run is gone' session_gone "$run" &&
    need 'no client is left' no_client &&
    need 'the session home is still there' has_session home
}

function q_detaches_without_other_session() {
  start_case && switch_to_run || return
  tmux kill-session -t '=home'
  tmux kill-session -t '=other'
  need 'home is gone' session_gone home &&
    need 'other is gone' session_gone other &&
    need 'the client is still on the run' is_on "$client" "$run" || return
  type_key q
  need 'the session of the run is gone' session_gone "$run" &&
    need 'no client is left' no_client
}

function switched_stays_later() {
  start_case && switch_to_run || return
  type_key q
  stays_on_home || return
  tmux kill-session -t '=home'
  need 'home is gone' session_gone home &&
    need 'the client is on other' is_on "$client" other
}

# start_printed_case: starts a run without a terminal, and sets kill_line to the
# kill-session command that the launcher printed.
function start_printed_case() {
  reason='the inner server did not start'
  start_inner || return
  reason='the run did not start, or its driver did not wait for a key'
  start_run || return
  reason='the launcher printed no kill-session command'
  kill_line=$(grep -o 'tmux kill-session -t .*' "$dir/launch.log")
}

# run_kill_line: runs the printed command, as if the user typed it. Its tmux is
# the script in $scratch/bin, which reaches only the inner server.
function run_kill_line() {
  eval "$kill_line" >"$dir/printed.log" 2>&1
}

function printed_kill_stops_own_run() {
  local kill_line
  start_printed_case || return
  save_state
  reason='the printed command failed'
  run_kill_line || return
  need 'the session of the run is gone' session_gone "$run"
}

# Without an exact target, tmux takes the -2 session, whose name starts with
# that of the closed run.
function printed_kill_stops_no_other() {
  local kill_line
  start_printed_case || return
  reason='the second session did not start'
  tmux new-session -d -s "$run-2" -x 200 -y 50 -- sleep 600 || return
  save_state
  reason='the session of the run did not close'
  tmux kill-session -t "=$run" || return
  need 'the session of the run is gone' session_gone "$run" || return
  reason='the printed command of a closed run succeeded'
  ! run_kill_line || return
  reason='the printed command stopped the -2 session'
  has_session "$run-2"
}

# read_places: sets places to the left edge, top edge, width and height of each
# pane of the run, and panes to its id. The keys are Progress, Live, and log for
# the Event log. Sets focus to the id of the pane with the focus.
function read_places() {
  local line name
  local -a words
  places=() panes=() focus=''
  for line in ${(f)"$(tmux list-panes -t "=$run:" -F "$pane_format" \
    2>/dev/null)"}; do
    words=("${(@s: :)line}")
    name=${words[8]:-log}
    places[$name]="${words[4,7]}"
    panes[$name]=${words[1]}
    if [[ ${words[2]} == 1 ]]; then
      focus=${words[1]}
    fi
  done
}

# at_start_places: each of the three panes has its place from the start. A view
# that opens on the other side of the split can differ by one cell, because tmux
# rounds the percentage.
function at_start_places() {
  local name
  local -a old new
  local -i i
  ((${#places} == 3)) || return
  for name in Progress Live log; do
    old=(${=start_places[$name]})
    new=(${=places[$name]})
    ((${#old} == 4 && ${#new} == 4)) || return
    for i in 1 2 3 4; do
      ((new[i] - old[i] <= 1 && old[i] - new[i] <= 1)) || return
    done
  done
}

# shows_watch <pane>: the view in the pane works.
function shows_watch() {
  [[ $(tmux capture-pane -p -t "$1" 2>/dev/null) == *'stub watch'* ]]
}

# pane_gone <pane>
function pane_gone() {
  local -a ids
  ids=(${(f)"$(tmux list-panes -a -F '#{pane_id}' 2>/dev/null)"})
  ((${ids[(Ie)$1]} == 0))
}

# pane_dead <pane>: its program has ended, and the pane is still there.
function pane_dead() {
  [[ $(tmux list-panes -t "$1" -F '#{pane_id} #{pane_dead}' 2>/dev/null) == \
    *"$1 1"* ]]
}

# start_dashboard <pane>: starts a run whose views work, and gives the focus to
# Progress, Live or log. Sets start_places.
function start_dashboard() {
  start_case || return
  reason='the run does not have the panes Progress, Live and Event log'
  read_places
  ((${#places} == 3)) || return
  start_places=("${(@kv)places}")
  need 'Progress works' shows_watch "${panes[Progress]}" &&
    need 'Live works' shows_watch "${panes[Live]}" || return
  reason="$1 did not get the focus"
  tmux select-pane -t "${panes[$1]}" || return
  save_state
}

# dashboard_opens <views>: claude_factory_dashboard says that it opened the
# views. Then both views work, and each pane is where it was at the start.
function dashboard_opens() {
  reason='claude_factory_dashboard failed'
  (cd -- "$scratch/repo" && claude_factory_dashboard my-plan) \
    </dev/null >"$dir/dashboard.log" 2>&1 || return
  reason="claude_factory_dashboard did not say that it opened $1"
  [[ $(<"$dir/dashboard.log") == \
    "claude_factory_dashboard: opened $1 in tmux session $run"$'\n'* ]] ||
    return
  read_places
  reason='a pane is not where it was at the start'
  at_start_places || return
  need 'Progress works again' shows_watch "${panes[Progress]}" &&
    need 'Live works again' shows_watch "${panes[Live]}"
}

# comes_back <views> <focus> <view>...: a Ctrl-C closes each view, and then
# claude_factory_dashboard opens the views. The pane with the focus, which stays
# open, keeps it.
function comes_back() {
  local views=$1 kept view
  start_dashboard "$2" || return
  kept=${panes[$2]}
  shift 2
  for view in "$@"; do
    reason="$view got no Ctrl-C"
    tmux send-keys -t "${panes[$view]}" C-c || return
    need "$view is closed" pane_gone "${panes[$view]}" || return
  done
  dashboard_opens "$views" || return
  reason='the focus moved'
  [[ $focus == "$kept" ]]
}

function live_comes_back() {
  comes_back Live Progress Live
}

function progress_comes_back() {
  comes_back Progress Live Progress
}

function both_come_back() {
  comes_back 'Progress and Live' log Progress Live
}

# tmux moves the focus when the dead pane closes.
function dead_live_comes_back_with_focus() {
  local dead pid
  start_dashboard Live || return
  dead=${panes[Live]}
  reason='Live got no TERM'
  pid=$(tmux display-message -p -t "$dead" '#{pane_pid}')
  [[ $pid == [0-9]## ]] && kill -TERM "$pid" || return
  need 'Live is dead' pane_dead "$dead" || return
  dashboard_opens Live || return
  reason='the new Live does not have the focus of the dead one'
  [[ ${panes[Live]} != "$dead" && $focus == "${panes[Live]}" ]]
}

# run_case <function>: runs a case in servers of its own. After a failure, it
# prints the reason and what tmux knew before and after.
function run_case() {
  local dir=$scratch/cases/$1 reason='' run='' driver_pane='' client='' \
    found_client='' focus=''
  local -A places panes start_places
  local -i passed=0
  mkdir -p -- "$dir"
  : >"$dir/launch.log"
  if "$1"; then
    passed=1
  else
    print_state >"$dir/after.log" 2>&1
    print -r -- "      $1: $reason"
    local file
    for file in "$dir"/{launch,popup,dashboard,printed,before,after}.log(N); do
      print -r -- "      --- ${file:t}"
      sed 's/^/      /' "$file"
    done
  fi
  if ! stop_servers; then
    print -r -- "      $1: its servers did not stop"
    passed=0
  fi
  ((passed))
}

# runner_shows_skip: run.zsh prints the skip line of a test file that passes,
# and no other line above the last one.
function runner_shows_skip() {
  local output
  cp -- "$repo/tools/claude-test/run.zsh" "$scratch/runner/run.zsh" || return
  print -rl -- "print -r -- 'other text'" "print -r -- 'skip no such tool'" \
    "print -r -- '1 of 1 assertions passed.'" \
    >"$scratch/runner/test_stub.zsh"
  output=$(zsh "$scratch/runner/run.zsh" 2>&1)
  [[ $output == $'skip  test_stub: no such tool\nok    test_stub: '* &&
    $output != *'other text'* ]] && return
  print -r -- "$output"
  return 1
}

# make_stub_tmux <version>: makes a tmux in $scratch/tmux-<version> that knows
# its version, and starts no server.
function make_stub_tmux() {
  local folder=$scratch/tmux-$1
  mkdir -p -- "$folder" || return
  cat >"$folder/tmux" <<EOF
#!/bin/sh
if [ "\$1" = -V ]; then
  echo 'tmux $1'
  exit
fi
echo 'stub tmux: no server' >&2
exit 1
EOF
  chmod +x "$folder/tmux"
}

# skips_with <PATH> <reason>: with this PATH, this test file prints the reason
# why it skips, and passes.
function skips_with() {
  local output
  local -i rc
  output=$(PATH=$1 HOME=$real_home CFRT_MUST_SKIP=1 "$SHELL" \
    "$repo/tools/claude-test/test_claude_factory_tmux.zsh" </dev/null 2>&1)
  rc=$?
  ((rc == 0)) && [[ $'\n'$output == \
    *$'\n'"skip $2"$'\n1 of 1 assertions passed.' ]] && return
  print -r -- "$output"
  return 1
}

# The case of failed_case_shows_state. In place of the printed command, it runs
# one that always leaves an error of tmux in printed.log.
function fails_on_purpose() {
  local kill_line="tmux kill-session -t '=no-such-run'"
  start_case && switch_to_run || return
  reason='tmux stopped a session that is not there'
  run_kill_line && return 1
  reason='this case always fails'
  return 1
}

# has_in_order <text> <part>...: the text has the parts, one after the other.
function has_in_order() {
  local rest=$1 part
  shift
  for part in "$@"; do
    [[ $rest == *"$part"* ]] || return
    rest=${rest#*"$part"}
  done
}

# failed_case_shows_state: a case that fails prints its reason and the output of
# the printed command. For the time before and after, it prints the clients with
# their sessions, the hooks and the panes of the run session and the text of the
# driver pane. The terminal shows that text too, so the order counts.
function failed_case_shows_state() {
  local output
  local -a state=(
    '- clients:' /dev/ ' is on factory-' '- sessions:'
    '- hooks of the run session factory-' client-session-changed run-shell
    '- panes of the run session factory-' ' Progress' ' Live'
    '- pane of the driver %' 'starts a shell here' '- terminal:'
  )
  run_case fails_on_purpose >"$scratch/failed-case.log" 2>&1
  output=$(<"$scratch/failed-case.log")
  has_in_order "$output" 'fails_on_purpose: this case always fails' \
    '--- printed.log' no-such-run '--- before.log' "${state[@]}" \
    '--- after.log' "${state[@]}" && return
  print -r -- "$output"
  return 1
}

# cleanup_removes_sockets: cleanup passes, and the socket folder is gone.
function cleanup_removes_sockets() {
  local folder=$sockets
  cleanup && [[ -n $folder && ! -e $folder ]]
}

if ! start_inner 2>"$scratch/start.log"; then
  skip "no tmux server can start: $(<"$scratch/start.log")"
fi
# A process of skips_with must have ended above. Without this, it would start
# more of them, without an end.
if [[ -n $CFRT_MUST_SKIP ]]; then
  print -ru2 -- 'This test file did not skip.'
  exit 1
fi

make_stub_tmux 3.5a && make_stub_tmux 3.6 || exit 1
assert 'the test skips without tmux' \
  skips_with "$scratch/no-tmux" 'tmux not found'
assert 'the test skips with a tmux that is too old' \
  skips_with "$scratch/tmux-3.5a:$PATH" \
  'tmux 3.6 or newer is needed, and this is: tmux 3.5a'
assert 'the test skips when no tmux server can start' \
  skips_with "$scratch/tmux-3.6:$PATH" \
  'no tmux server can start: stub tmux: no server'
assert 'run.zsh shows a skip of a file that passes' runner_shows_skip
assert 'q keeps a switched client' run_case q_keeps_switched
assert 'q closes a popup' run_case q_closes_popup
assert 'TERM keeps a switched client' run_case term_keeps_switched
assert 'kill-session keeps a switched client' \
  run_case kill_session_keeps_switched
assert 'q keeps a client that switched from a session with the name 0' \
  run_case q_keeps_switched_from_zero
assert 'q keeps a client that switched after a rename of the session' \
  run_case q_keeps_switched_after_rename
assert 'q detaches a client that only attached' run_case q_detaches_attached
assert 'q detaches a switched client with no other session' \
  run_case q_detaches_without_other_session
assert 'a switched client stays after another session closes' \
  run_case switched_stays_later
assert 'Live comes back to its place, and the focus stays' \
  run_case live_comes_back
assert 'Progress comes back to its place, and the focus stays' \
  run_case progress_comes_back
assert 'both views come back to their places, and the focus stays' \
  run_case both_come_back
assert 'a new Live has the place and the focus of a dead one' \
  run_case dead_live_comes_back_with_focus
assert 'the printed kill-session command stops its own run' \
  run_case printed_kill_stops_own_run
assert 'the printed kill-session command of a closed run stops no other session' \
  run_case printed_kill_stops_no_other
assert 'a case that fails prints what tmux knew' failed_case_shows_state
assert 'the test stops its servers and removes their sockets' \
  cleanup_removes_sockets

print -r -- $'\n'"$((total - failures)) of $total assertions passed."
((failures == 0))
