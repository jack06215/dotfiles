#!/usr/bin/env zsh
# Tests for the scripts of agent-hatch that read the record of a coding agent
# (@hatch) or of a factory run (@hatch_run): executable_agents.sh and
# executable_picker.sh in dot_config/tmux/agent-hatch/scripts. The last cases
# run them together with _claude_factory_run in
# dot_config/zsh/src/claude.zsh.tmpl, which writes the record of a run. tmux,
# ps and the driver are stubs, so nothing talks to a real tmux, and no real
# claude or notification starts.
#
#   zsh tools/claude-test/test_agent_hatch.zsh
#
# The scratch folder stays in $TMPDIR, so that you can look at the panes and
# the output of each case. The script prints its path.

emulate -R zsh
setopt typeset_silent no_bg_nice extended_glob

# The git config of the user can turn on core.fsmonitor. git then starts a
# daemon for the scratch repository, which stays after the test.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid \
  GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

typeset repo=${0:A:h:h:h}
typeset real_zsh=${commands[zsh]}
typeset scripts=$repo/dot_config/tmux/agent-hatch/scripts
integer failures=0 total=0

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

typeset scratch
scratch=$(mktemp -d "${TMPDIR:-/tmp}/agent_hatch-test.XXXXXX") || exit 1
scratch=${scratch:A}
print -r -- "Scratch folder: $scratch"

mkdir -p -- "$scratch/bin" "$scratch/cases" "$scratch/zdotdir/src"

# The scripts hide the errors of tmux, so the stubs write each call that they
# do not know to this file.
export STUB_UNKNOWN=$scratch/unknown.log

# A pane is the folder $STUB_DIR/panes/<pane id>. It has one file for each
# format variable and for each option that is set. A global option is a file in
# $STUB_DIR/options. An empty file is the same as an option that is not set.
cat >"$scratch/bin/tmux" <<'EOF'
#!/usr/bin/env bash
unknown() {
  printf 'tmux: %s\n' "$*" >>"$STUB_UNKNOWN"
  exit 1
}

# value <pane folder> <name>: sets REPLY. An option that is not set is empty.
value() {
  REPLY=''
  if [[ -e $1/$2 ]]; then
    REPLY=$(<"$1/$2")
  elif [[ $2 != @* ]]; then
    unknown "format variable $2"
  fi
}

# expand <pane folder> <format>: prints the format with the values of the pane.
expand() {
  local rest=$2 out=''
  local variable='^#\{(@?[a-z_]+)\}'
  local conditional='^#\{\?(@[a-z_]+),#\{(@[a-z_]+)\},#\{(@[a-z_]+)\}\}'
  local match first second
  while [[ $rest == *'#'* ]]; do
    out+=${rest%%'#'*}
    rest="#${rest#*'#'}"
    if [[ $rest == '#S'* ]]; then
      match='#S'
      value "$1" session_name
    elif [[ $rest =~ $variable ]]; then
      match=${BASH_REMATCH[0]}
      value "$1" "${BASH_REMATCH[1]}"
    elif [[ $rest =~ $conditional ]]; then
      match=${BASH_REMATCH[0]}
      first=${BASH_REMATCH[2]}
      second=${BASH_REMATCH[3]}
      value "$1" "${BASH_REMATCH[1]}"
      if [[ -n $REPLY ]]; then
        value "$1" "$first"
      else
        value "$1" "$second"
      fi
    else
      unknown "format $2"
    fi
    out+=$REPLY
    rest=${rest:${#match}}
  done
  printf '%s\n' "$out$rest"
}

# set_option <argument>...: sets or removes an option of a pane.
set_option() {
  local pane='' format='' remove=''
  while [[ ${1:-} == -* ]]; do
    case $1 in
      -p) ;;
      -F) format=1 ;;
      -u) remove=1 ;;
      -t)
        pane=$STUB_DIR/panes/$2
        shift
        ;;
      *) unknown "set-option $*" ;;
    esac
    shift
  done
  [[ -n $pane && -d $pane && ${1:-} == @* ]] || unknown "set-option $*"
  if [[ -n $remove && $# == 1 ]]; then
    : >"$pane/$1"
  elif [[ -z $remove && $# == 2 ]]; then
    if [[ -n $format ]]; then
      expand "$pane" "$2" >"$pane/$1"
    else
      printf '%s\n' "$2" >"$pane/$1"
    fi
  else
    unknown "set-option $*"
  fi
}

if [[ $# == 4 && "$1 $2 $3" == 'list-panes -a -F' ]]; then
  for pane in "$STUB_DIR"/panes/*; do
    # The session of the last pane can be gone.
    [[ -d $pane ]] || continue
    expand "$pane" "$4"
  done
elif [[ $# == 5 && "$1 $2 $3" == 'display-message -p -t' ]]; then
  [[ -d $STUB_DIR/panes/$4 ]] || unknown "$@"
  expand "$STUB_DIR/panes/$4" "$5"
elif [[ $# == 5 && "$1 $2 $4" == 'list-panes -t -F' ]]; then
  # Each pane of a case is alone in its window.
  [[ -d $STUB_DIR/panes/$3 ]] || unknown "$@"
  expand "$STUB_DIR/panes/$3" "$5"
elif [[ $# == 3 && "$1 $2" == 'select-pane -t' ]]; then
  [[ -d $STUB_DIR/panes/$3 ]] || unknown "$@"
elif [[ $# == 3 && "$1 $2" == 'kill-session -t' ]]; then
  # Each pane of a case is alone in its session.
  pane=$(grep -lxF -- "$3" "$STUB_DIR"/panes/*/session_id) || unknown "$@"
  rm -rf -- "${pane%/*}"
elif [[ "$1 $2" == 'set-option -p' ]]; then
  set_option "${@:2}"
elif [[ $# == 3 && "$1 $2" == 'show-option -gqv' ]]; then
  if [[ -e $STUB_DIR/options/$3 ]]; then
    cat "$STUB_DIR/options/$3"
  fi
else
  unknown "$@"
fi
EOF

# STUB_PID is the leader of the foreground process group of each terminal. As
# the real ps, the stub puts spaces before it.
cat >"$scratch/bin/ps" <<'EOF'
#!/usr/bin/env bash
if [[ $# == 4 && "$1 $2 $3" == '-o tpgid= -t' ]] \
  && grep -qxF "/dev/$4" "$STUB_DIR"/panes/*/pane_tty; then
  printf '  %s\n' "$STUB_PID"
else
  printf 'ps: %s\n' "$*" >>"$STUB_UNKNOWN"
  exit 1
fi
EOF

# The driver of a factory run, with the result file as its argument. It has two
# agents, one after the other, whose hooks write @hatch. At each point, it makes
# the file at-<point>, and waits for the file go-<point> from the test. With
# STUB_LEAVE, something kills a third agent, which leaves its record. driver.pid
# is empty when the driver has ended.
cat >"$scratch/driver" <<'EOF'
#!/usr/bin/env bash
result_file=$1
echo "$$" >"$STUB_DIR/driver.pid"
trap ': >"$STUB_DIR/driver.pid"' EXIT
trap 'echo TERM >"$STUB_DIR/driver.signal"
  echo "Stopped: the stub got TERM." >"$result_file"
  exit 4' TERM

point() {
  local i
  : >"$STUB_DIR/at-$1"
  for ((i = 0; i < 200; i++)); do
    [[ -e $STUB_DIR/go-$1 ]] && return
    sleep 0.05
  done
  echo "The test did not pass the point $1." >"$result_file"
  exit 1
}

agent_starts() {
  tmux set-option -p -F -t "$TMUX_PANE" @hatch \
    "claude|busy|$(date +%s)|session-1|#{pane_current_command}"
}

agent_ends() {
  tmux set-option -p -u -t "$TMUX_PANE" @hatch
}

point start
agent_starts
point agent-1
agent_ends
point between
agent_starts
point agent-2
agent_ends
point last
if [[ -n $STUB_LEAVE ]]; then
  agent_starts
  point left
fi
echo 'Completed: the stub is done.' >"$result_file"
EOF

# _claude_factory_run ends with exec zsh -i, which would wait for input.
cat >"$scratch/bin/zsh" <<EOF
#!/usr/bin/env bash
if [[ \$1 == -i ]]; then
  exit 0
fi
exec "$real_zsh" "\$@"
EOF
print -r -- '#!/usr/bin/env bash' >"$scratch/bin/caffeinate"
cat >"$scratch/zdotdir/src/notify.zsh" <<'EOF'
function notify() {
  print -rl -- "$@" >"$STUB_DIR/notify.log"
}
EOF
chmod +x "$scratch/driver" "$scratch"/bin/*
export ZDOTDIR=$scratch/zdotdir
path=("$scratch/bin" $path)

# new_case <name>: makes the folder of the case, without a pane.
function new_case() {
  dir=$scratch/cases/$1
  mkdir -p -- "$dir/panes" "$dir/options"
  export STUB_DIR=$dir STUB_PID='' STUB_LEAVE=''
}

# add_pane <number> <command>: adds the pane %<number>, without a record.
function add_pane() {
  local pane=$dir/panes/%$1
  mkdir -p -- "$pane"
  print -r -- "%$1" >"$pane/pane_id"
  print -r -- "$2" >"$pane/pane_current_command"
  print -r -- "/dev/ttys00$1" >"$pane/pane_tty"
  print -r -- work >"$pane/session_name"
  print -r -- "\$$1" >"$pane/session_id"
  print -r -- 1 >"$pane/pane_active"
  print -r -- 0 >"$pane/pane_in_mode"
  print -r -- "$1" >"$pane/window_index"
  print -r -- 0 >"$pane/pane_index"
  print -r -- "$scratch" >"$pane/pane_current_path"
}

# set_record <number> <option> <agent> <state> <command> [<age in seconds>]
# As the real writers, it gives a session id only to an agent.
function set_record() {
  local id=''
  [[ $2 == @hatch ]] && id=session-$1
  print -r -- "$3|$4|$((EPOCHSECONDS - ${6:-0}))|$id|$5" \
    >"$dir/panes/%$1/$2"
}

# read_rows: sets rows to the rows of the picker, and counts to the line of
# the status bar.
function read_rows() {
  bash "$scripts/executable_agents.sh" >"$dir/rows" 2>"$dir/rows.err"
  bash "$scripts/executable_agents.sh" --counts >"$dir/counts" \
    2>"$dir/counts.err"
  rows=(${(f)"$(<"$dir/rows")"})
  counts=$(<"$dir/counts")
}

# read_columns <row>: sets the columns of the picker from this row. The colors
# stay in them.
function read_columns() {
  local -a fields
  fields=("${(@ps:\t:)rows[$1]}")
  icon=${fields[4]} agent=${fields[5]} age=${fields[6]}
}

# plain <text>: prints the text without its color codes.
function plain() {
  print -r -- "${1//$'\e['[0-9;]#m/}"
}

# kill_pane <number>: runs `picker.sh --kill` for the pane, whose foreground
# process is a background process of this test. Sets rc to the exit code of
# that process: 143 after a TERM, and 137 when no TERM came, because then the
# KILL from here ends it.
function kill_pane() {
  sleep 30 &
  local pid=$!
  export STUB_PID=$pid
  bash "$scripts/executable_picker.sh" --kill "%$1" >"$dir/kill.log" 2>&1
  # A TERM that is on its way must arrive before the KILL.
  sleep 0.3
  kill -KILL "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  rc=$?
}

# load: sources the functions of claude.zsh.
function load() {
  local lib=$scratch/claude.zsh
  chezmoi execute-template \
    --override-data '{"myComputer":{"isCompanyMachine":false}}' \
    --file "$repo/dot_config/zsh/src/claude.zsh.tmpl" >"$lib" &&
    source -- "$lib"
}

# wait_until <command> [<argument>...]: waits until the command succeeds. Fails
# after some seconds.
function wait_until() {
  local -i tries=0
  until "$@"; do
    ((tries++ < 100)) || return 1
    sleep 0.05
  done
}

# start_run [open]: runs _claude_factory_run in the background, as the window of
# the pane %0 would. Sets launcher to its process id. Returns when the driver is
# at its first point and the record is there, or did not come in time.
#
# With open, stdin stays open, so that the launcher waits for a key after the
# end. keys_fd is then the file descriptor for the keys. Without it, stdin has
# ended, which is the same as Enter.
function start_run() {
  local keys=/dev/null
  if [[ ${1:-} == open ]]; then
    keys=$dir/keys
    mkfifo -- "$keys" || return
    exec {keys_fd}<>"$keys"
  fi
  add_pane 0 zsh
  (
    exec <"$keys"
    export TMUX_PANE=%0
    cd -- "$scratch/repo" &&
      _claude_factory_run my-plan "${(q)scratch}/driver ${(q)dir}/result" \
        "$dir/result"
  ) >"$dir/window.log" 2>&1 &
  launcher=$!
  wait_until [ -e "$dir/at-start" ]
  wait_until [ -s "$dir/panes/%0/@hatch_run" ]
}

# go <point> [<next point>]: lets the driver leave the point, and waits until
# it is at the next one.
function go() {
  : >"$dir/go-$1"
  (($# == 1)) || wait_until [ -e "$dir/at-$2" ]
}

# finish_driver: lets the driver pass all its points.
function finish_driver() {
  local point
  for point in start agent-1 between agent-2 last left; do
    go "$point"
  done
}

# waits_for_key: the launcher shows its text, and is still there a moment
# later. By then it has dropped the earlier keys.
function waits_for_key() {
  wait_until grep -q 'starts a shell here' "$dir/window.log" || return 1
  sleep 0.3
  ! launcher_ended
}

# launcher_ended: the process of start_run is gone.
function launcher_ended() {
  ! kill -0 "$launcher" 2>/dev/null
}

# end_run: waits for the end of the run. Fails when it does not come. Ends the
# launcher and the driver if they are still there.
function end_run() {
  local -i ended=1
  if ! wait_until launcher_ended; then
    ended=0
    kill -KILL "$launcher" 2>/dev/null
  fi
  if [[ -s $dir/driver.pid ]]; then
    kill -KILL "$(<"$dir/driver.pid")" 2>/dev/null
  fi
  wait "$launcher" 2>/dev/null
  if ((keys_fd > 0)); then
    exec {keys_fd}>&-
    keys_fd=0
  fi
  ((ended))
}

# is_only_row <agent> <state>: the picker has one row, with this agent and this
# state.
function is_only_row() {
  read_rows
  ((${#rows} == 1)) || return 1
  read_columns 1
  [[ $(plain "$agent") == "$1"' '# && $icon == *"$2"' '# ]]
}

# has_no_row: the picker has no row, and the status bar counts nothing.
function has_no_row() {
  read_rows
  [[ ${#rows} == 0 && $counts == '0 0 0' ]]
}

zmodload zsh/datetime
typeset dir counts icon agent age claude_agent launcher
typeset -a rows
integer rc keys_fd=0

print -r -- $'\n# Rows: a run'

new_case run
add_pane 1 zsh
set_record 1 @hatch_run claude-factory busy zsh
read_rows
read_columns 1
assert 'a run record gives a row' \
  eval '[[ $#rows == 1 && $agent == *claude-factory* && $icon == *working ]]'
assert 'the status bar counts a run as working' [ "$counts" = '0 0 1' ]

new_case columns
add_pane 1 claude
set_record 1 @hatch claude busy claude 60
add_pane 2 zsh
set_record 2 @hatch_run claude-factory busy zsh 120
read_rows
read_columns 1
claude_agent=$agent
read_columns 2
assert 'the name of a run has the color of claude' \
  eval '[[ $agent == *claude-factory* && $claude_agent == $'\''\e'\''* &&
    ${agent%%claude*} == "${claude_agent%%claude*}" ]]'
assert 'the agent column is equally wide in all rows' \
  eval '[[ "$(plain "$claude_agent")|" == "claude        |" &&
    "$(plain "$agent")|" == "claude-factory|" ]]'

new_case idle
add_pane 1 zsh
set_record 1 @hatch_run claude-factory idle zsh
read_rows
read_columns 1
assert 'an idle run record gives an idle row' \
  eval '[[ $#rows == 1 && $icon == *idle* && $counts == "0 1 0" ]]'

new_case age
add_pane 1 zsh
set_record 1 @hatch_run claude-factory busy zsh 7200
read_rows
read_columns 1
assert 'the age counts from the time in the run record' \
  eval '[[ $age == " "#2h ]]'

print -r -- $'\n# Rows: a run and an agent on one pane'

new_case both
add_pane 1 zsh
set_record 1 @hatch claude busy zsh
set_record 1 @hatch_run claude-factory busy zsh
read_rows
read_columns 1
assert 'the record of an agent wins' \
  eval '[[ $#rows == 1 && $(plain "$agent") == claude" "# ]]'

set_record 1 @hatch claude waiting zsh
read_rows
read_columns 1
assert 'an agent that waits keeps its state' \
  eval '[[ $#rows == 1 && $icon == *waiting && $counts == "1 0 0" ]]'

rm -f -- "$dir/panes/%1/@hatch"
read_rows
read_columns 1
assert 'the run has a row again when the record of the agent goes' \
  eval '[[ $#rows == 1 && $agent == *claude-factory* ]]'

print -r -- $'\n# Rows: no row, and the order'

new_case old
add_pane 1 vim
set_record 1 @hatch_run claude-factory busy zsh
read_rows
assert 'an old run record gives no row' \
  eval '[[ $#rows == 0 && $counts == "0 0 0" ]]'

new_case none
add_pane 1 zsh
read_rows
assert 'a pane without a record gives no row' \
  eval '[[ $#rows == 0 && $counts == "0 0 0" ]]'

# The run is the first pane and has the newer record, so that only the state
# can put the agent above it.
new_case order
add_pane 1 zsh
set_record 1 @hatch_run claude-factory busy zsh
add_pane 2 claude
set_record 2 @hatch claude waiting claude 3600
read_rows
assert 'an agent that waits stands above a run' \
  eval '[[ $#rows == 2 && $rows[1] == *waiting* &&
    $rows[2] == *claude-factory* ]]'

print -r -- $'\n# Kill'

new_case kill-run
add_pane 1 zsh
set_record 1 @hatch_run claude-factory busy zsh
kill_pane 1
assert 'kill sends TERM for a run record' [ $rc -eq 143 ]

new_case kill-agent
add_pane 1 claude
set_record 1 @hatch claude busy claude
kill_pane 1
assert 'kill sends TERM for the record of an agent' [ $rc -eq 143 ]

new_case kill-old
add_pane 1 vim
set_record 1 @hatch_run claude-factory busy zsh
kill_pane 1
assert 'kill leaves the process of an old run record alone' [ $rc -eq 137 ]

new_case kill-none
add_pane 1 zsh
kill_pane 1
assert 'kill leaves a pane without a record alone' [ $rc -eq 137 ]

print -r -- $'\n# A run of _claude_factory_run'

load || exit 1
git init -q --initial-branch=work "$scratch/repo" || exit 1
(cd -- "$scratch/repo" && git commit -q --allow-empty -m seed) || exit 1

new_case factory
start_run
assert 'a run has a row before its first agent' \
  is_only_row claude-factory working
go start agent-1
assert 'an agent of the run has the only row' is_only_row claude working
go agent-1 between
assert 'a run has a row between two agents' is_only_row claude-factory working
go between agent-2
assert 'the second agent has the only row' is_only_row claude working
go agent-2 last
assert 'a run has a row after its last agent' \
  is_only_row claude-factory working
go last
assert 'the run ends' end_run
assert 'the row is gone after the end' has_no_row
assert 'the notification has the result' \
  grep -q '^Completed: the stub is done' "$dir/notify.log"

new_case factory-left
STUB_LEAVE=1
start_run
go start agent-1
go agent-1 between
go between agent-2
go agent-2 last
go last left
assert 'an agent that something killed leaves its row' \
  is_only_row claude working
go left
assert 'the run ends' end_run
assert 'the row is gone after the end, also when an agent leaves its record' \
  has_no_row

new_case factory-kill
start_run
assert 'the run has a row to stop it' is_only_row claude-factory working
STUB_PID=$launcher
bash "$scripts/executable_picker.sh" --kill %0 >"$dir/kill.log" 2>&1
assert 'the stopped run ends' end_run
assert 'ctrl-x stops a run while only the driver works' eval \
  '[[ -e $dir/driver.signal ]] && has_no_row &&
    grep -q "^Stopped: the stub got TERM" "$dir/notify.log"'

print -r -- $'\n# A run that has ended, before a key'

new_case ended-enter
start_run open
finish_driver
assert 'the launcher waits for a key' waits_for_key
assert 'a run that has ended has an idle row' eval \
  'is_only_row claude-factory idle && [[ $counts == "0 1 0" ]]'
print -n -u "$keys_fd" '\n'
assert 'the launcher ends after Enter' end_run
assert 'the row goes with Enter' eval \
  '[[ -d $dir/panes/%0 ]] && has_no_row'

new_case ended-q
STUB_LEAVE=1
start_run open
finish_driver
assert 'the launcher waits for a key' waits_for_key
assert 'an agent record that is left does not hide the idle row' \
  is_only_row claude-factory idle
print -n -u "$keys_fd" q
assert 'the launcher ends after q' end_run
assert 'the row goes with q' eval '[[ ! -d $dir/panes/%0 ]] && has_no_row'

new_case ended-kill
start_run open
STUB_PID=$launcher
bash "$scripts/executable_picker.sh" --kill %0 >"$dir/kill.log" 2>&1
assert 'the launcher waits for a key' waits_for_key
assert 'a run that ctrl-x stopped keeps an idle row' eval \
  '[[ -e $dir/driver.signal ]] && is_only_row claude-factory idle'
bash "$scripts/executable_picker.sh" --kill %0 >>"$dir/kill.log" 2>&1
assert 'the launcher ends after a second ctrl-x' end_run
assert 'ctrl-x closes the dashboard of a run that has ended' eval \
  '[[ ! -d $dir/panes/%0 ]] && has_no_row'

print -r -- $'\n# The stubs'

assert 'the stub knew each call' [ ! -e "$STUB_UNKNOWN" ]

print -r -- $'\n'"$((total - failures)) of $total assertions passed."
((failures == 0))
