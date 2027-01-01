#!/usr/bin/env zsh
# Tests for claude_factory_run and claude_factory_dashboard in
# dot_config/zsh/src/claude.zsh.tmpl, with stub claude_factory, zsh, caffeinate,
# stty, tmux and notify. No real claude, tmux or notification starts.
#
#   zsh tools/claude-test/test_claude_factory_run.zsh
#
# The scratch folder stays in $TMPDIR, so that you can look at the output of
# each case. The script prints its path.

emulate -R zsh
setopt typeset_silent no_bg_nice extended_glob

# The git config of the user can turn on core.fsmonitor. git then starts a
# daemon for the scratch repository, which stays after the test.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid \
  GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

typeset repo=${0:A:h:h:h}
typeset real_zsh=${commands[zsh]}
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

# has <file> <text>: the file contains the text.
function has() {
  [[ -r $1 && $(<"$1") == *"$2"* ]]
}

# lacks <file> <text>: the file does not contain the text.
function lacks() {
  [[ -r $1 && $(<"$1") != *"$2"* ]]
}

# has_lines <file> <line>...: the lines follow each other in the file.
function has_lines() {
  [[ -r $1 && $'\n'$(<"$1")$'\n' == *$'\n'"${(pj:\n:)argv[2,-1]}"$'\n'* ]]
}

# is_lines <file> <line>...: the file holds these lines and no other.
function is_lines() {
  [[ -r $1 && $(<"$1") == "${(pj:\n:)argv[2,-1]}" ]]
}

typeset scratch
scratch=$(mktemp -d "${TMPDIR:-/tmp}/claude_factory_run-test.XXXXXX") || exit 1
scratch=${scratch:A}
print -r -- "Scratch folder: $scratch"

mkdir -p -- "$scratch/bin" "$scratch/zdotdir/src" "$scratch/cases" \
  "$scratch/tmp"
# The launcher puts the result file of the driver there.
export TMPDIR=$scratch/tmp

# Each stub records what it got under $STUB_DIR, the folder of the case. As the
# real driver, this one empties the result file first, writes its last line
# there, and writes nothing there for a flag that it does not know (exit code
# 2). STUB_RESULT is the line. It is empty for a driver that something killed.
# With STUB_WAIT, the driver works until the file driver.go is there, or for
# about 10 seconds. driver.pid is empty when the driver has ended.
#
# A call for the help leaves its record in help.args, help.cwd and help.stdin,
# and always prints an error too. With STUB_OLD_DRIVER, the help does not name
# --notify-command. STUB_HELP_RC is the exit code of the help.
#
# With STUB_NOTICE, the driver gives this text to its notify command while it
# works. It splits the command as the real driver does, and uses no shell.
cat >"$scratch/claude_factory" <<'EOF'
#!/usr/bin/env bash
subcommand=$1
if [[ $2 == --help ]]; then
  printf '%s\n' "$@" >>"$STUB_DIR/help.args"
  pwd -P >"$STUB_DIR/help.cwd"
  cat >"$STUB_DIR/help.stdin"
  echo "usage: claude_factory $subcommand [-h] [--result-file FILE]"
  if [[ -z $STUB_OLD_DRIVER ]]; then
    echo '  --notify-command COMMAND'
  fi
  echo 'stub help error' >&2
  exit "$STUB_HELP_RC"
fi
printf '%s\n' "$@" >>"$STUB_DIR/$subcommand.args"
pwd -P >"$STUB_DIR/$subcommand.cwd"
printf '%s\n' "$STUB_ENV" >"$STUB_DIR/$subcommand.env"

if [[ $subcommand == status ]]; then
  if [[ $2 == lost-* ]]; then
    echo "claude_factory: $2/plan.md cannot be read" >&2
    exit 1
  fi
  echo 'stub status'
  exit 0
fi
if [[ $subcommand == watch ]]; then
  echo 'stub watch'
  # A Ctrl-C in a terminal goes to the view and to the shell that started it.
  if [[ $STUB_WATCH_RC == 130 ]]; then
    kill -INT "$PPID"
  fi
  exit "$STUB_WATCH_RC"
fi

if [[ $STUB_RC == 2 ]]; then
  echo 'claude_factory: error: unrecognized arguments' >&2
  exit 2
fi
result_file=/dev/null
notify_command=''
while (($# > 0)); do
  if [[ $1 == --result-file ]]; then
    result_file=$2
  elif [[ $1 == --notify-command ]]; then
    notify_command=$2
  fi
  shift
done
: >"$result_file"
echo "$$" >"$STUB_DIR/driver.pid"
trap ': >"$STUB_DIR/driver.pid"' EXIT
trap 'echo TERM >"$STUB_DIR/driver.signal"
  echo "Stopped: the stub got TERM." >"$result_file"
  exit 4' TERM

before=$(git symbolic-ref --short HEAD)
if [[ -n $STUB_BRANCH ]]; then
  git switch -q "$STUB_BRANCH"
fi
# Two commits with the same parent, message and second are the same commit, so
# each case has its own message.
git commit -q --allow-empty -m "stub step commit of ${STUB_DIR##*/}"
echo 'stub report'
if [[ -n $STUB_NOTICE && -n $notify_command ]]; then
  python3 -c 'import shlex, subprocess, sys
subprocess.run([*shlex.split(sys.argv[1]), sys.argv[2]])' \
    "$notify_command" "$STUB_NOTICE"
fi
if [[ -n $STUB_WAIT ]]; then
  echo ready >"$STUB_DIR/driver.ready"
  for ((i = 0; i < 100; i++)); do
    [[ -e $STUB_DIR/driver.go ]] && break
    sleep 0.1
  done
fi
# A queue ends on the branch that was checked out before it.
if [[ $subcommand == queue ]]; then
  git switch -q "$before"
fi
if [[ -n $STUB_RESULT ]]; then
  echo "$STUB_RESULT" >"$result_file"
fi
exit "${STUB_RC:-0}"
EOF

# _claude_factory_run ends with exec zsh -i, which would wait for input.
cat >"$scratch/bin/zsh" <<EOF
#!/usr/bin/env bash
if [[ \$1 == -i ]]; then
  pwd -P >"\$STUB_DIR/shell.cwd"
  exit 0
fi
exec "$real_zsh" "\$@"
EOF

print -r -- '#!/usr/bin/env bash' >"$scratch/bin/caffeinate"
# No fault in a test can then show a notification on the machine.
print -r -- '#!/usr/bin/env bash' >"$scratch/bin/terminal-notifier"
# For the commands that start in a new shell, which has no tmux function.
# STUB_CLIENTS is the list of the clients, with an empty line for a client that
# has only attached. STUB_BIN_ERROR is the command that fails with an error.
# STUB_SESSIONS, STUB_ALL_PANES, STUB_VIEWS, STUB_SESSION and STUB_OPTIONS are
# the same as for the function tmux below, but @factory_plans comes from
# STUB_OPTIONS here. A pane that splits another is always %20.
cat >"$scratch/bin/tmux" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"$STUB_DIR/tmux-bin.log"
if [[ $1 == "$STUB_BIN_ERROR" ]]; then
  echo "stub tmux: $1 failed" >&2
  exit 1
fi
if [[ $1 == list-clients && -n $STUB_CLIENTS ]]; then
  printf '%s\n' "$STUB_CLIENTS"
fi
if [[ $1 == has-session && " $STUB_SESSIONS " != *" $3 "* ]]; then
  echo "stub tmux: can't find session: $3" >&2
  exit 1
fi
case $1 in
  list-panes)
    if [[ $2 == -a ]]; then
      printf '%s\n' "$STUB_ALL_PANES"
    elif [[ $* == *@factory_view* ]]; then
      printf '%s\n' "$STUB_VIEWS"
    fi
    ;;
  show-options)
    while IFS= read -r line; do
      if [[ $line == "$4 $5 "* ]]; then
        printf '%s\n' "${line#"$4 $5 "}"
      fi
    done <<<"$STUB_OPTIONS"
    ;;
  display-message) printf '%s\n' "$STUB_SESSION" ;;
  split-window) echo %20 ;;
esac
EOF
# STUB_TTY is the state of the terminal. It is empty when stdin is no terminal.
cat >"$scratch/bin/stty" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_DIR/stty.log"
[[ -n $STUB_TTY ]] || exit 1
if [[ $1 == -g ]]; then
  printf '%s\n' "$STUB_TTY"
fi
EOF
chmod +x "$scratch/claude_factory" "$scratch"/bin/*

# notify.log has the last call, and notify-all.log has each one. With
# STUB_NOTIFY_TERM, a TERM comes while the notification goes out. $$ would be
# the process id of this script.
cat >"$scratch/zdotdir/src/notify.zsh" <<'EOF'
function notify() {
  print -rl -- "$@" >"$STUB_DIR/notify.log"
  print -rl -- "$@" >>"$STUB_DIR/notify-all.log"
  if [[ -n $STUB_NOTIFY_TERM ]]; then
    zmodload zsh/system
    kill -TERM "$sysparams[pid]"
  fi
}
EOF

path=("$scratch/bin" $path)
export ZDOTDIR=$scratch/zdotdir

# As the real one: assignments first, then a quoted command.
function pycli_cmdline() {
  [[ $1 == claude_factory ]] || return 1
  print -r -- "STUB_ENV=set PATH=\"\$PATH\" ${(q)scratch}/claude_factory" \
    "${(j: :)${(q)@[2,-1]}}"
}

# tmux.log gets each argument on a line. The words after -- go to pane-0.cmd for
# the first pane of the session, and to pane-1.cmd and pane-2.cmd for the panes
# that split it, so that a test can run them. The id of a pane is its number
# after a %.
#
# STUB_SESSIONS has the names that are taken, each one with a = before it and a
# space between them. has-session fails with an error for any other target.
# STUB_SESSION is the name of the session. It is empty for a session that is
# gone. STUB_SIZE is the width and the height of the client. It is empty when
# no client is there. STUB_PANES is the list of the panes. STUB_FOCUS has a line
# for each pane: 1 for the pane with the focus, and 1 for a pane in copy mode.
# STUB_SESSION_ID is the id of the session. STUB_SPLIT_RC is the exit code of a
# split. STUB_OPTION_RC is the exit code of set-option, and STUB_HOOK_RC that of
# set-hook. Each prints an error when it is not 0. With STUB_RECORD_TERM, a TERM
# comes as soon as the pane has the busy record, as from a ctrl-x on the new
# row. The stub first waits until the driver can note a TERM, which needs
# STUB_WAIT.
#
# STUB_ALL_PANES is the list of the panes of the server with their plans, and
# STUB_VIEWS that of the panes of the window with their views. STUB_LIST_RC is
# the exit code of list-panes, which prints an error when it is not 0.
# STUB_OPTIONS has a line for each option of a pane that show-options finds: the
# pane, the option and the value. It takes @factory_plans from STUB_ALL_PANES.
# STUB_FIRST_PANE is the number of the first
# pane that the stub makes. A test without new-session sets it, so that no new
# pane gets the id of the Event log.
function tmux() {
  print -rl -- "$@" >>"$STUB_DIR/tmux.log"
  local -a panes
  local -i number
  local line
  case $1 in
    has-session)
      if [[ " $STUB_SESSIONS " != *" $3 "* ]]; then
        print -ru2 -- "stub tmux: can't find session: $3"
        return 1
      fi
      ;;
    set-hook)
      if [[ $STUB_HOOK_RC != 0 ]]; then
        print -ru2 -- 'stub tmux: no such hook'
        return $STUB_HOOK_RC
      fi
      ;;
    set-option)
      if [[ $STUB_OPTION_RC != 0 ]]; then
        print -ru2 -- 'stub tmux: no such pane'
        return $STUB_OPTION_RC
      fi
      if [[ -n $STUB_RECORD_TERM && $* == *'claude-factory|busy|'* ]]; then
        wait_until [ -e "$STUB_DIR/driver.ready" ]
        zmodload zsh/system
        kill -TERM "$sysparams[pid]"
      fi
      ;;
    new-session|split-window)
      [[ $1 == split-window && $STUB_SPLIT_RC != 0 ]] && return $STUB_SPLIT_RC
      panes=("$STUB_DIR"/pane-*.cmd(N))
      print -rN -- "${(@)argv[${argv[(i)--]}+1,-1]}" \
        >"$STUB_DIR/pane-$((number = STUB_FIRST_PANE + ${#panes})).cmd"
      print -r -- "%$number"
      ;;
    display-message)
      if [[ $* == *client_width* ]]; then
        print -r -- "${STUB_SIZE:- }"
      elif [[ $* == *session_id* ]]; then
        print -r -- "$STUB_SESSION_ID"
      else
        print -r -- "$STUB_SESSION"
      fi
      ;;
    show-options)
      # show-options -pqv -t <pane> <option>
      for line in "${(@f)STUB_OPTIONS}" \
        "${(@)${(@f)STUB_ALL_PANES}/ / @factory_plans }"; do
        if [[ $line == "$4 $5 "* ]]; then
          print -r -- "${line#"$4 $5 "}"
        fi
      done
      ;;
    list-panes)
      if [[ $STUB_LIST_RC != 0 ]]; then
        print -ru2 -- 'stub tmux: no server running'
        return $STUB_LIST_RC
      fi
      if [[ $2 == -a ]]; then
        print -r -- "$STUB_ALL_PANES"
      elif [[ $* == *@factory_view* ]]; then
        print -r -- "$STUB_VIEWS"
      elif [[ $* == *pane_in_mode* ]]; then
        print -r -- "$STUB_FOCUS"
      else
        print -r -- "$STUB_PANES"
      fi
      ;;
  esac
  return 0
}

# load <true or false>: sources the functions that a company machine gets, or
# those of another machine.
function load() {
  local lib=$scratch/claude-company-$1.zsh
  chezmoi execute-template \
    --override-data "{\"myComputer\":{\"isCompanyMachine\":$1}}" \
    --file "$repo/dot_config/zsh/src/claude.zsh.tmpl" >"$lib" &&
    source -- "$lib"
}
load false || exit 1

print -r -- $'\n# The scratch repository'

assert 'git reads no config of the user or of the system' \
  [ "$(git var GIT_CONFIG_GLOBAL):$(git var GIT_CONFIG_SYSTEM)" = /dev/null: ]

typeset scratch_repo=$scratch/repo
mkdir -p -- "$scratch_repo/sub/my plan"
cd -- "$scratch_repo" || exit 1
git init -q --initial-branch=work || exit 1
git commit -q --allow-empty -m seed || exit 1

# new_case <name>: makes the folder of the case and clears the stub settings.
# TMUX_PANE is a pane of the stub, so that the pane of the user never counts.
function new_case() {
  dir=$scratch/cases/$1
  mkdir -p -- "$dir"
  export STUB_DIR=$dir STUB_RC=0 STUB_WAIT='' STUB_BRANCH='' STUB_SESSION='' \
    STUB_SIZE='' STUB_PANES='' STUB_SPLIT_RC=0 STUB_WATCH_RC=0 \
    STUB_OPTION_RC=0 TMUX_PANE=%0 STUB_FOCUS=$'0 1\n1 0\n0 0' \
    STUB_SESSION_ID='$7' STUB_TTY='' STUB_NOTIFY_TERM='' \
    STUB_RECORD_TERM='' STUB_CLIENTS='' STUB_HOOK_RC=0 STUB_BIN_ERROR='' \
    STUB_SESSIONS='' STUB_ALL_PANES='' STUB_VIEWS='' STUB_LIST_RC=0 \
    STUB_OPTIONS='' STUB_FIRST_PANE=0 STUB_OLD_DRIVER='' STUB_HELP_RC=0 \
    STUB_NOTICE='' \
    STUB_RESULT='Completed: 1 commit, $0.50. Nothing needs you.'
}

# launch <folder> <argument>...: runs claude_factory_run from the folder. Sets
# session to the name of the tmux session.
function launch() {
  (cd -- "$1" && claude_factory_run "${(@)argv[2,-1]}") \
    </dev/null >"$dir/launch.log" 2>&1
  local -i status_of_launch=$?
  session=$(grep -m1 '^factory-' "$dir/tmux.log" 2>/dev/null)
  return $status_of_launch
}

# read_result_file <run or queue>: sets result_file to the file that the driver
# got for its result. Fails when its name does not have the time of the start.
function read_result_file() {
  local -a words
  words=("${(@f)$(<"$dir/$1.args")}")
  result_file=${words[${words[(ie)--result-file]}+1]}
  [[ $result_file == \
    "$TMPDIR"/factory-[0-9](#c8)-[0-9](#c6).result ]]
}

# read_notify_command <run or queue> <library> <label>: sets notify_command to
# the first notify command that the driver got. Fails when the words in it are
# not those that load the library and call the function with the label.
function read_notify_command() {
  local -a words expected
  words=("${(@f)$(<"$dir/$1.args")}")
  notify_command=${words[${words[(ie)--notify-command]}+1]}
  expected=(zsh -c 'source -- "$1" && _claude_factory_notify "$2" "$3"'
    zsh "$2" "$3")
  [[ "$(python3 -c 'import shlex, sys
print(*shlex.split(sys.argv[1]), sep="\n")' "$notify_command")" == \
    "${(pj:\n:)expected}" ]]
}

# open_window: runs the words that the launcher gave to `tmux new-session`, in
# a new shell without the functions of this script.
function open_window() {
  local -a words
  words=("${(@0)$(<"$dir/pane-0.cmd")}")
  (cd -- "$scratch_repo" && "${(@)words[1,-2]}") \
    </dev/null >"$dir/window.log" 2>&1
}

# open_view <1 or 2>: the same for a pane that splits the window. watch.args
# then holds only what this view gave to claude_factory.
function open_view() {
  local -a words
  words=("${(@0)$(<"$dir/pane-$1.cmd")}")
  rm -f -- "$dir/watch.args"
  "${(@)words[1,-2]}" </dev/null >"$dir/watch.log" 2>&1
}

# read_hook: sets hook to the value of the hook that the launcher set. Fails
# when the launcher set none on the session.
function read_hook() {
  local before=$'\n'"set-hook"$'\n-t\n'"=$session:"$'\nclient-session-changed\n'
  local text=$'\n'$(<"$dir/tmux.log")$'\n'
  hook=''
  [[ $text == *"$before"* ]] || return 1
  hook=${${text#*"$before"}%%$'\n'*}
  [[ $hook == "run-shell -b '"*"'" ]]
}

# plans_come_back <plan>...: the value that the launcher recorded on the Event
# log gives these plans, and no other word.
function plans_come_back() {
  local before=$'\nset-option\n-p\n-t\n%0\n@factory_plans\n'
  local text=$'\n'$(<"$dir/tmux.log")$'\n' value
  [[ $text == *"$before"* ]] || return 1
  value=${${text#*"$before"}%%$'\n'*}
  local -a words
  words=("${(@Q)${(z)value}}")
  ((${#words} == $#)) && [[ ${(pj:\0:)words} == "${(pj:\0:)@}" ]]
}

# run_hook: runs the script of the hook, as run-shell does after it expands the
# formats.
function run_hook() {
  local script=${${hook#"run-shell -b '"}%"'"}
  sh -c "${script//'##'/#}" </dev/null >"$dir/hook.log" 2>&1
}

# lacks_lines <file> <line>...: these lines do not follow each other in it.
function lacks_lines() {
  [[ -r $1 ]] && ! has_lines "$@"
}

# run_window <run or queue> [<signal>]: runs _claude_factory_run as the tmux
# window would, and sends the signal (TERM) to it when STUB_WAIT is set and the
# stub driver works.
function run_window() {
  (
    cd -- "$scratch_repo" &&
      _claude_factory_run my-plan \
        "$(pycli_cmdline claude_factory "$1" my-plan \
          --result-file "$dir/result")" "$dir/result"
  ) </dev/null >"$dir/window.log" 2>&1 &
  local pid=$!
  if [[ -n $STUB_WAIT ]]; then
    local -i tries=0
    while [[ ! -e $dir/driver.ready ]] && ((tries++ < 100)); do
      sleep 0.1
    done
    kill -"${2:-TERM}" "$pid"
  fi
  wait "$pid"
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

# start_window: runs _claude_factory_run in the background, as the tmux window
# would, with a stdin that stays open. Sets launcher to its process id, and
# keys_fd to the file descriptor that send_key writes to.
function start_window() {
  mkfifo -- "$dir/keys" || return
  exec {keys_fd}<>"$dir/keys"
  # The launcher must not hold the pipe open for writing itself.
  (
    exec <"$dir/keys" {keys_fd}>&-
    cd -- "$scratch_repo" &&
      _claude_factory_run my-plan \
        "$(pycli_cmdline claude_factory run my-plan \
          --result-file "$dir/result")" "$dir/result"
  ) >"$dir/window.log" 2>&1 &
  launcher=$!
}

# send_key <key>
function send_key() {
  print -rn -u "$keys_fd" -- "$1"
}

# read_keys_left: sets keys_left to the keys that nothing has read. After the
# launcher has started its shell, these are the keys that the shell would read.
function read_keys_left() {
  local key
  keys_left=''
  while read -t 0 -u "$keys_fd" -k 1 key; do
    keys_left+=$key
  done
}

# close_stdin: the stdin of the launcher ends.
function close_stdin() {
  exec {keys_fd}>&-
  keys_fd=0
}

# waits_for_key: the launcher shows its text, and is still there a moment
# later, without a shell. By then it has dropped the earlier keys.
function waits_for_key() {
  wait_until has "$dir/window.log" 'starts a shell here' || return 1
  sleep 0.3
  kill -0 "$launcher" 2>/dev/null && no_shell
}

# window_ended: the process of start_window is gone.
function window_ended() {
  ! kill -0 "$launcher" 2>/dev/null
}

# end_window: waits for the end of the launcher. Fails when it does not come.
# Ends the launcher and the driver if they are still there.
function end_window() {
  local -i ended=1
  if ! wait_until window_ended; then
    ended=0
    kill -KILL "$launcher" 2>/dev/null
  fi
  if [[ -s $dir/driver.pid ]]; then
    kill -KILL "$(<"$dir/driver.pid")" 2>/dev/null
  fi
  wait "$launcher" 2>/dev/null
  ((keys_fd == 0)) || close_stdin
  ((ended))
}

# no_shell: no interactive shell started.
function no_shell() {
  [[ ! -e $dir/shell.cwd ]]
}

# closes_session: the window closed its session by the id, and no pane.
function closes_session() {
  has_lines "$dir/tmux.log" kill-session -t "$STUB_SESSION_ID" &&
    lacks "$dir/tmux.log" kill-pane
}

# records_run: the window wrote the record of the run on the pane %0. Sets
# record_time to the time in it.
function records_run() {
  local -a lines words
  local -i at
  words=(set-option -p -F -t %0 @hatch_run)
  lines=("${(@f)$(<"$dir/tmux.log")}")
  at=${lines[(ie)@hatch_run]}
  ((at >= ${#words})) || return 1
  [[ "${lines[at-${#words}+1,at]}" == "$words" ]] || return 1
  [[ ${lines[at+1]} == \
    'claude-factory|busy|'[0-9]##'||#{pane_current_command}' ]] || return 1
  record_time=${${(s:|:)lines[at+1]}[3]}
}

# records_idle: the window made the record of the run idle. Sets idle_time to
# the time in it.
function records_idle() {
  local text=$'\n'$(<"$dir/tmux.log")$'\n'
  local start=$'\n@hatch_run\nclaude-factory|idle|'
  [[ $text == *"$start"[0-9]##'||#{pane_current_command}'$'\n'* ]] || return 1
  idle_time=${${text##*"$start"}%%'|'*}
}

# read_last_stty: sets last_stty to the last call of stty.
function read_last_stty() {
  last_stty=$(tail -n 1 "$dir/stty.log")
}

# removes <option>: the window removed the option from the pane %0.
function removes() {
  has_lines "$dir/tmux.log" set-option -p -u -t %0 "$1"
}

typeset dir session result_file record_time idle_time launcher keys_left
typeset notify_command library=$scratch/claude-company-false.zsh
integer rc keys_fd=0

print -r -- $'\n# Launch: arguments'

new_case usage
launch "$scratch_repo"
rc=$?
assert 'no plan gives the usage and 64' [ $rc -eq 64 ]
launch "$scratch_repo" --run-usd 5
rc=$?
assert 'a flag in place of the plan gives 64' [ $rc -eq 64 ]
assert 'no tmux command ran' [ ! -e "$dir/tmux.log" ]
launch "$scratch" my-plan
rc=$?
assert 'a folder that is not in a repository is refused' [ $rc -eq 1 ]

print -r -- $'\n# Launch: plans that cannot be read'

new_case unreadable
launch "$scratch_repo" lost-one my-plan lost-two
rc=$?
assert 'the launcher fails' [ $rc -eq 1 ]
assert 'the reason shows for the first one' \
  has "$dir/launch.log" 'lost-one/plan.md cannot be read'
assert 'the reason shows for the last one' \
  has "$dir/launch.log" 'lost-two/plan.md cannot be read'
assert 'no tmux command ran' [ ! -e "$dir/tmux.log" ]

print -r -- $'\n# Launch: one plan'

new_case launch
STUB_WAIT=1 STUB_SIZE='196 54'
zmodload zsh/datetime
float start=$EPOCHREALTIME
launch "$scratch_repo/sub" my-plan --run-usd 60 --stop-at 06:30
rc=$?
assert 'the launcher succeeds' [ $rc -eq 0 ]
assert 'the launcher returns at once' eval '((EPOCHREALTIME - start < 5))'
assert 'the launcher only reads the plan' \
  is_lines "$dir/status.args" status my-plan
assert 'it reads the plan from the repository root' \
  is_lines "$dir/status.cwd" "$scratch_repo"
assert 'it does not show the status' lacks "$dir/launch.log" 'stub status'
assert 'the driver does not run in the foreground' [ ! -e "$dir/run.args" ]
assert 'the session starts in the repository root, as large as the client' \
  has_lines "$dir/tmux.log" -c "$scratch_repo" -x 196 -y 54
assert 'the session has the name of its plan' [ "$session" = factory-my-plan ]
assert 'the launcher shows no error about a name that is free' \
  lacks "$dir/launch.log" 'stub tmux'
assert 'the session gets the @hatch_dedicated mark' has_lines \
  "$dir/tmux.log" set-option -t "=$session:" @hatch_dedicated claude
assert 'the session gets detach-on-destroy' has_lines \
  "$dir/tmux.log" set-option -t "=$session:" detach-on-destroy on
assert 'Progress opens above the pane of the driver' has_lines \
  "$dir/tmux.log" split-window -v -b -l 80% -P -F '#{pane_id}' -t %0
assert 'Live opens on the right of Progress' has_lines \
  "$dir/tmux.log" split-window -h -l 55% -P -F '#{pane_id}' -t %1
assert 'the borders show the names of the panes' \
  has_lines "$dir/tmux.log" -t %0 pane-border-format ' #{pane_title} '
assert 'the borders are visible' \
  has_lines "$dir/tmux.log" -t %0 pane-border-status top
typeset pane title
for pane title in %0 'Event log' %1 Progress %2 Live; do
  assert "the name of pane $pane is $title" \
    has_lines "$dir/tmux.log" select-pane -t "$pane" -T "$title"
done
for pane in %1 %2; do
  assert "the run closes pane $pane at its end" \
    has_lines "$dir/tmux.log" set-option -p -t "$pane" @overnight_watch 1
done
for pane title in %1 Progress %2 Live; do
  assert "each view says which one it is: $title" has_lines \
    "$dir/tmux.log" set-option -p -t "$pane" @factory_view "$title"
done
assert 'the event log records the plans and the root' eval \
  'has_lines "$dir/tmux.log" set-option -p -t %0 @factory_plans my-plan &&
    has_lines "$dir/tmux.log" set-option -p -t %0 @factory_root \
      "$scratch_repo"'
assert 'the run does not close its own pane' \
  lacks_lines "$dir/tmux.log" -t %0 @overnight_watch 1
assert 'a view that fails stays open' \
  has_lines "$dir/tmux.log" set-option -w -t %0 remain-on-exit failed
assert 'the shell at the end does not stay open' \
  has_lines "$dir/tmux.log" set-option -p -t %0 remain-on-exit off
assert 'the text names the plan' \
  has "$dir/launch.log" "started my-plan in tmux session $session"

STUB_WAIT=''
open_window
assert 'the name of the result file has the time of the start' \
  read_result_file run
assert 'the driver gets a notify command: one plan' \
  read_notify_command run "$library" my-plan
assert 'the window starts the driver with the plan and the flags' \
  is_lines "$dir/run.args" run my-plan --result-file \
  "$result_file" --draft-pr --notify-command "$notify_command" \
  --run-usd 60 --stop-at 06:30
assert 'the help call is for the subcommand of the run' \
  is_lines "$dir/help.args" run --help
assert 'the help call runs in the repository root' \
  is_lines "$dir/help.cwd" "$scratch_repo"
assert 'the launcher hides the errors of the help call' \
  lacks "$dir/launch.log" 'stub help error'
assert 'the driver gets the assignments of pycli_cmdline' \
  has "$dir/run.env" set
assert 'the driver runs in the repository root' \
  is_lines "$dir/run.cwd" "$scratch_repo"
assert 'the notification gives the result line of the driver' \
  has "$dir/notify.log" "$STUB_RESULT"
assert 'the result file is gone' [ ! -e "$result_file" ]
open_view 1
assert 'Progress watches the plan' is_lines "$dir/watch.args" watch my-plan
assert 'Progress shows the view' has "$dir/watch.log" 'stub watch'
open_view 2
assert 'Live watches the plan as it happens' \
  is_lines "$dir/watch.args" watch my-plan --live
STUB_WATCH_RC=130
open_view 1
rc=$?
assert 'a view that ends with a Ctrl-C is no failure' [ $rc -eq 0 ]
STUB_WATCH_RC=2
open_view 1
rc=$?
assert 'a view that fails gives its exit code' [ $rc -eq 2 ]

# printed <word> <file> <session>: runs the `tmux <word> ...` command at the end
# of a line of the file, as if the user typed it. The stub tmux records what it
# gets: the exact name of the session as one argument, and no other target.
function printed() {
  local line
  line=$(grep -o "tmux $1 -t .*" "$2") || return 1
  : >"$dir/tmux.log"
  eval "$line" 2>>"$dir/printed.log" &&
    is_lines "$dir/tmux.log" "$1" -t "=$3"
}
assert 'the printed attach command works in zsh' \
  printed attach "$dir/launch.log" "$session"
assert 'the printed kill-session command works in zsh' \
  printed kill-session "$dir/launch.log" "$session"

print -r -- $'\n# Launch: the clients that switched into the session'

new_case hook
launch "$scratch_repo" my-plan
typeset hook
assert 'the session of a run gets the hook for its clients' read_hook
STUB_CLIENTS=$'/dev/ttys001\n\n/dev/ttys002'
run_hook
rc=$?
assert 'the hook keeps each client that switched in' eval '((rc == 0)) &&
  is_lines "$dir/tmux-bin.log" \
    list-clients -t "$STUB_SESSION_ID" \
    -F "#{?#{!=:#{client_last_session},},#{client_name},}" \
    refresh-client -t /dev/ttys001 -f no-detach-on-destroy \
    refresh-client -t /dev/ttys002 -f no-detach-on-destroy'

# The second list is that of a popup, which has only attached.
typeset clients
for clients in '' $'\n'; do
  new_case "hook-no-client-${#clients}"
  launch "$scratch_repo" my-plan
  read_hook
  STUB_CLIENTS=$clients
  run_hook
  rc=$?
  assert "the hook changes no client when none switched in: ${(qqqq)clients}" \
    eval '((rc == 0)) && [[ ! -s $dir/hook.log ]] &&
      has "$dir/tmux-bin.log" list-clients &&
      lacks "$dir/tmux-bin.log" refresh-client'
done

# As when the session or a client is gone before the hook runs.
typeset failing
for failing in list-clients refresh-client; do
  new_case "hook-$failing-error"
  launch "$scratch_repo" my-plan
  read_hook
  STUB_CLIENTS=$'/dev/ttys001\n/dev/ttys002' STUB_BIN_ERROR=$failing
  run_hook
  rc=$?
  assert "the hook shows no error in tmux when $failing fails" \
    eval '((rc == 0)) && [[ ! -s $dir/hook.log ]] &&
      has_lines "$dir/tmux-bin.log" "$failing" -t'
done

new_case hook-no-id
STUB_SESSION_ID=''
launch "$scratch_repo" my-plan
rc=$?
assert 'without the id of the session, there is no hook' eval '((rc == 0)) &&
  lacks "$dir/tmux.log" set-hook && has "$dir/launch.log" "started my-plan"'

new_case hook-error
STUB_HOOK_RC=1
launch "$scratch_repo" my-plan
rc=$?
assert 'a tmux that refuses the hook stops nothing' eval '((rc == 0)) &&
  has "$dir/tmux.log" set-hook && has "$dir/launch.log" "started my-plan" &&
  lacks "$dir/launch.log" "stub tmux"'

print -r -- $'\n# Launch: the texts about the row in the picker'

new_case texts
launch "$scratch_repo" my-plan
open_window
assert 'no text says that the row needs an agent' eval \
  'lacks "$dir/launch.log" "only while an agent" &&
    lacks "$dir/window.log" "only while an agent" &&
    has "$dir/window.log" ctrl-x'
assert 'the texts name the command: the launcher' has_lines "$dir/launch.log" \
  'Watch: prefix + u, then Enter on its row. M-d closes the view.' \
  'Progress or Live gone? claude_factory_dashboard my-plan'
assert 'the texts name the command: the window' has "$dir/window.log" \
  'does nothing here. claude_factory_dashboard <plan> opens them again.'

new_case texts-queue
launch "$scratch_repo" 'sub/my plan/plan.md' other-plan
assert 'the text of a queue has the name of its first plan' \
  has_lines "$dir/launch.log" \
  'Progress or Live gone? claude_factory_dashboard my plan'

print -r -- $'\n# Launch: three plans'

new_case three
launch "$scratch_repo/sub" plan-a 'my plan' plan-c --queue-usd 60
rc=$?
assert 'the launcher succeeds' [ $rc -eq 0 ]
assert 'the launcher reads each plan, and a path becomes absolute' \
  is_lines "$dir/status.args" status plan-a \
  status "$scratch_repo/sub/my plan" status plan-c
assert 'without a client, the window is not as small as the default' \
  has_lines "$dir/tmux.log" -x 200 -y 50
open_view 1
assert 'Progress watches each plan, in their order' \
  is_lines "$dir/watch.args" watch plan-a "$scratch_repo/sub/my plan" plan-c
open_view 2
assert 'Live watches each plan, in their order' is_lines "$dir/watch.args" \
  watch plan-a "$scratch_repo/sub/my plan" plan-c --live
assert 'the plans come back as they were: three plans' \
  plans_come_back plan-a "$scratch_repo/sub/my plan" plan-c
assert 'a queue has the first plan and the number of the others' \
  [ "$session" = factory-plan-a+2 ]
assert 'the text says how many plans start' \
  has "$dir/launch.log" "started 3 plans in tmux session $session"
open_window
assert 'the name of the result file of a queue has the time of the start' \
  read_result_file queue
assert 'the driver gets a notify command: a queue' \
  read_notify_command queue "$library" '3 plans'
assert 'the window starts a queue with the plans in their order' \
  is_lines "$dir/queue.args" queue plan-a "$scratch_repo/sub/my plan" plan-c \
  --result-file "$result_file" --draft-pr \
  --notify-command "$notify_command" --queue-usd 60
assert 'the help call is for the subcommand of the queue' \
  is_lines "$dir/help.args" queue --help
assert 'no single run starts' [ ! -e "$dir/run.args" ]
assert 'the subtitle says how many plans ran' \
  has "$dir/notify.log" 'repo (3 plans)'

print -r -- $'\n# Launch: the name of the session'

new_case name-taken
STUB_SESSIONS='=factory-my-plan'
launch "$scratch_repo" my-plan
assert 'a second run gets a number' [ "$session" = factory-my-plan-2 ]
assert 'each tmux command gets the name with the number' eval \
  'has_lines "$dir/tmux.log" -t "=$session:" @hatch_dedicated claude &&
    read_hook && lacks_lines "$dir/tmux.log" -t "=factory-my-plan:"'
assert 'the text has the name with the number' \
  has "$dir/launch.log" "tmux kill-session -t '=$session'"

new_case name-taken-twice
STUB_SESSIONS='=factory-my-plan =factory-my-plan-2'
launch "$scratch_repo" my-plan
assert 'a third run gets the next number' [ "$session" = factory-my-plan-3 ]

new_case name-taken-queue
STUB_SESSIONS='=factory-my-plan+1'
launch "$scratch_repo" my-plan other-plan
assert 'a second queue gets a number' [ "$session" = factory-my-plan+1-2 ]

# name_is <folder> <plan> <name>: a run of the plan, from the folder, gets a
# session with the name.
integer name_cases=0
function name_is() {
  name_cases+=1
  new_case "name-$name_cases"
  launch "$1" "$2"
  [[ $session == "$3" ]] && return
  print -r -- "      the name is $session"
  return 1
}
typeset plan_folder="$scratch_repo/sub/my plan"
assert 'a path to a plan.md gives the name of its folder' \
  name_is "$scratch_repo" 'sub/my plan/plan.md' factory-my-plan
assert 'a plan.md of the current folder gives the name of that folder' \
  name_is "$plan_folder" plan.md factory-my-plan
assert 'a path to a plan.md in the home folder gives the name of its folder' \
  name_is "$scratch_repo" '~/plans/gaps/plan.md' factory-gaps
assert 'a path to a folder gives its last part' \
  name_is "$scratch_repo" 'sub/my plan/' factory-my-plan
assert 'the current folder gives its name' \
  name_is "$plan_folder" . factory-my-plan
assert 'a path to a folder in the home folder gives its last part' \
  name_is "$scratch_repo" '~/plans/gaps/' factory-gaps
assert 'a character that is not ASCII, or that tmux reads, becomes a dash' \
  name_is "$scratch_repo" 'v1.2:a#b_Cé' factory-v1-2-a-b_C-

# Only the calls that need this folder get it as HOME, because chezmoi needs
# the real one.
typeset scratch_home=$scratch/scratch-home
mkdir -p -- "$scratch_home"
HOME=$scratch_home assert \
  'a plan.md directly in the home folder gives the name of the home folder' \
  name_is "$scratch_repo" '~/plan.md' factory-scratch-home
HOME=$scratch_home assert 'the home folder gives its name' \
  name_is "$scratch_repo" '~' factory-scratch-home
HOME=$scratch_home assert 'the home folder with a slash gives its name' \
  name_is "$scratch_repo" '~/' factory-scratch-home
HOME=$scratch_home assert 'a path in the home folder is normalised' \
  name_is "$scratch_repo" '~/plans/../plan.md' factory-scratch-home
HOME=$scratch_home assert 'after the ~, no character is a pattern or code' \
  name_is "$scratch_repo" '~/a*[b]$HOME$(echo c)/plan.md' \
  'factory-a--b--HOME--echo-c-'
# A pattern that matches no file would keep its text, so these match one.
mkdir -p -- "$scratch_home/axb"
: >"$scratch_home/axb/plan.md"
HOME=$scratch_home assert 'after the ~, a ? that matches a file is text' \
  name_is "$scratch_repo" '~/a?b/plan.md' factory-a-b
HOME=$scratch_home assert 'after the ~, a * that matches a file is text' \
  name_is "$scratch_repo" '~/a*b/plan.md' factory-a-b
HOME=$scratch_home assert 'after the ~, a [x] that matches a file is text' \
  name_is "$scratch_repo" '~/a[x]b/plan.md' factory-a-x-b
HOME=$scratch_home assert 'after the ~, a [ without its ] is text' \
  name_is "$scratch_repo" '~/[/plan.md' factory--
assert 'zsh prints no error about the pattern' eval \
  'has "$dir/launch.log" started && lacks "$dir/launch.log" "bad pattern"'
HOME=$scratch_home assert 'only the leading ~ is expanded' \
  name_is "$scratch_repo" '~x:~' factory--x--
typeset root_home=~root
assert 'a ~ with the name of a user gives the home folder of that user' \
  name_is "$scratch_repo" '~root/plan.md' "factory-${root_home:t}"
assert 'a ~ with the name of no user keeps its text' \
  name_is "$scratch_repo" '~no-such-user-x/plans/gaps/plan.md' factory-gaps
assert 'zsh prints no error about the user' eval \
  'has "$dir/launch.log" started && lacks "$dir/launch.log" "no such user"'
# zsh also reads ~name as the variable name when that is an absolute path. The
# launcher once had the rest of the path in such a variable.
assert 'a ~ with the name of a variable for the rest of the path is text' \
  name_is "$scratch_repo" '~rest/plan.md' factory--rest

new_case home-plan
HOME=$scratch_home launch "$scratch_repo" '~/plan.md'
assert 'the text has the name of the home folder, and not the ~' \
  has_lines "$dir/launch.log" \
  'Progress or Live gone? claude_factory_dashboard scratch-home'
assert 'the plan is recorded as it was typed' plans_come_back '~/plan.md'
open_window
assert 'the driver gets the plan as it was typed' \
  has_lines "$dir/run.args" run '~/plan.md'

print -r -- $'\n# Launch: a window that cannot be split'

new_case no-split
STUB_SPLIT_RC=1
launch "$scratch_repo" my-plan
rc=$?
assert 'the launcher succeeds without the views' [ $rc -eq 0 ]
open_window
assert 'the driver runs' has_lines "$dir/run.args" run my-plan

print -r -- $'\n# Launch: a tmux that refuses each option'

new_case launch-option-error
STUB_OPTION_RC=1
launch "$scratch_repo" my-plan
rc=$?
assert 'the launcher succeeds without the options' [ $rc -eq 0 ]
assert 'both views open without the options' eval \
  'has_lines "$dir/tmux.log" select-pane -t %1 -T Progress &&
    has_lines "$dir/tmux.log" select-pane -t %2 -T Live'

print -r -- $'\n# Launch: a company machine'

new_case company
load true
launch "$scratch_repo" my-plan
open_window
load false
assert 'the result file of a company machine has the time of the start' \
  read_result_file run
assert 'the driver gets a notify command: a company machine' \
  read_notify_command run "$scratch/claude-company-true.zsh" my-plan
assert 'the driver does not get --draft-pr' is_lines "$dir/run.args" \
  run my-plan --result-file "$result_file" --notify-command "$notify_command"

print -r -- $'\n# Launch: words that a shell would change'

new_case words
typeset odd="it's a \$HOME *; plan"
launch "$scratch_repo" "$odd" --run-usd '1 "2" $3'
open_window
assert 'odd characters become a dash' \
  [ "$session" = factory-it-s-a--HOME----plan ]
assert 'odd characters do not change the name of the result file' \
  read_result_file run
assert 'the driver gets a notify command: odd characters' \
  read_notify_command run "$library" "$odd"
assert 'the driver gets them unchanged' is_lines "$dir/run.args" run "$odd" \
  --result-file "$result_file" --draft-pr \
  --notify-command "$notify_command" --run-usd '1 "2" $3'
open_view 2
assert 'a view gets them unchanged' \
  is_lines "$dir/watch.args" watch "$odd" --live
assert 'the plans come back as they were: odd characters' plans_come_back "$odd"
assert 'the subtitle holds the plan' has "$dir/notify.log" "repo ($odd)"

print -r -- $'\n# Launch: the notify command of the driver'

new_case old-driver
STUB_OLD_DRIVER=1 STUB_NOTICE='An agent waits.'
launch "$scratch_repo" my-plan --run-usd 60
rc=$?
open_window
read_result_file run
assert 'an older driver gets no notify command' eval '((rc == 0)) &&
  is_lines "$dir/help.args" run --help &&
  is_lines "$dir/run.args" run my-plan --result-file "$result_file" \
    --draft-pr --run-usd 60'
assert 'the notification at the end comes with an older driver' \
  is_lines "$dir/notify-all.log" "$STUB_RESULT" 'Claude factory' \
  'repo (my-plan)' Glass

new_case help-error
STUB_HELP_RC=1
launch "$scratch_repo" my-plan
rc=$?
open_window
read_result_file run
assert 'a help call that fails adds nothing and stops nothing' eval \
  '((rc == 0)) && is_lines "$dir/run.args" run my-plan \
    --result-file "$result_file" --draft-pr'

new_case help-stdin
(cd -- "$scratch_repo" && claude_factory_run my-plan) \
  <<<'typed ahead' >"$dir/launch.log" 2>&1
assert 'the help call does not read the stdin of the user' eval \
  '[[ -e $dir/help.stdin && ! -s $dir/help.stdin ]]'

new_case notice
STUB_SESSION=factory-my-plan STUB_NOTICE='An agent waits for a usage limit.'
launch "$scratch_repo" my-plan
open_window
assert 'a notice of the driver sends a notification' \
  is_lines "$dir/notify-all.log" \
  "$STUB_NOTICE See tmux session factory-my-plan (M-s)." \
  'Claude factory' 'repo (my-plan)' Glass \
  "$STUB_RESULT See tmux session factory-my-plan (M-s)." \
  'Claude factory' 'repo (my-plan)' Glass
assert 'the notice asks for the session of its own pane' \
  has_lines "$dir/tmux-bin.log" display-message -p -t %0 '#S'

new_case notice-no-session
STUB_NOTICE='An agent waits for a usage limit.'
launch "$scratch_repo" my-plan
open_window
assert 'a notice without a session names none' \
  is_lines "$dir/notify-all.log" \
  "$STUB_NOTICE" 'Claude factory' 'repo (my-plan)' Glass \
  "$STUB_RESULT" 'Claude factory' 'repo (my-plan)' Glass

new_case notice-words
STUB_NOTICE="it's \"late\" in \$HOME * \\ \`id\`; \$(id)"
launch "$scratch_repo" "$odd"
open_window
assert 'a label and a text with quotes and $ arrive unchanged' \
  has_lines "$dir/notify-all.log" \
  "$STUB_NOTICE" 'Claude factory' "repo ($odd)" Glass "$STUB_RESULT"

new_case notice-user
STUB_NOTICE='An agent waits.'
typeset user_command="sh -c 'echo \"\$2\" >\"\$1\"' sh ${(qq)dir}/by-user"
launch "$scratch_repo" my-plan --notify-command "$user_command"
open_window
read_result_file run
read_notify_command run "$library" my-plan
assert 'a notify command of the user wins' eval \
  'is_lines "$dir/run.args" run my-plan --result-file "$result_file" \
    --draft-pr --notify-command "$notify_command" \
    --notify-command "$user_command" &&
    is_lines "$dir/by-user" "$STUB_NOTICE" &&
    lacks "$dir/notify-all.log" "$STUB_NOTICE"'

print -r -- $'\n# The commands for a shell without the functions'

# Claude Code and other programs start zshfn, with the name of its symlink.
typeset command_dir=$scratch/command
mkdir -p -- "$command_dir"
ln -s -- "$repo/dot_local/bin/executable_zshfn" \
  "$command_dir/claude_factory_run"
assert 'chezmoi makes the command a symlink to zshfn' \
  is_lines "$repo/dot_local/bin/symlink_claude_factory_run" zshfn

# launch_command <argument>...: runs the command from the scratch repository.
# Its shell has no function of this script, so it gets the tmux of the folder
# bin.
function launch_command() {
  (cd -- "$scratch_repo" && zsh "$command_dir/claude_factory_run" "$@") \
    </dev/null >"$dir/launch.log" 2>&1
}

new_case command-without-library
launch_command my-plan
rc=$?
assert 'a library that is missing gives 69' [ $rc -eq 69 ]
assert 'the error names the library' \
  has "$dir/launch.log" "cannot read $ZDOTDIR/src/pycli.zsh"

cp -- "$scratch/claude-company-false.zsh" "$ZDOTDIR/src/claude.zsh"
print -rl -- "typeset -g scratch=${(q)scratch}" "$(functions pycli_cmdline)" \
  >"$ZDOTDIR/src/pycli.zsh"

new_case command
launch_command my-plan --run-usd 60
rc=$?
assert 'the command succeeds' [ $rc -eq 0 ]
assert 'it reads the plan' is_lines "$dir/status.args" status my-plan
assert 'the text names the plan' \
  has "$dir/launch.log" 'started my-plan in tmux session factory-my-plan'
assert 'the window loads the library that has the function' \
  has_lines "$dir/tmux-bin.log" zsh "$ZDOTDIR/src/claude.zsh" my-plan
assert 'the driver gets the flags' has "$dir/tmux-bin.log" '--run-usd 60'

new_case command-name-taken
STUB_SESSIONS='=factory-my-plan'
launch_command my-plan
assert 'a second run of the command gets a number' \
  has "$dir/launch.log" 'started my-plan in tmux session factory-my-plan-2'

new_case command-usage
launch_command
rc=$?
assert 'the command gives the exit code of the function' [ $rc -eq 64 ]

ln -s -- "$repo/dot_local/bin/executable_zshfn" \
  "$command_dir/claude_factory_dashboard"
assert 'chezmoi makes the dashboard command a symlink to zshfn' \
  is_lines "$repo/dot_local/bin/symlink_claude_factory_dashboard" zshfn

# dashboard_command <argument>...: as launch_command, for the dashboard.
function dashboard_command() {
  (cd -- "$scratch_repo" && zsh "$command_dir/claude_factory_dashboard" "$@") \
    </dev/null >"$dir/out.log" 2>"$dir/err.log"
}

# Live is missing, so the command also needs pycli_cmdline.
new_case command-dashboard
STUB_SESSION=renamed STUB_ALL_PANES=$'%0 my-plan\n%1 '
STUB_VIEWS=$'%1 0 Progress\n%0 0 '
STUB_OPTIONS="%0 @factory_root $scratch_repo"$'\n%0 @factory_plans my-plan'
dashboard_command my-plan
rc=$?
assert 'the dashboard command finds a dashboard' eval '((rc == 0)) &&
  has_lines "$dir/out.log" \
    "claude_factory_dashboard: opened Live in tmux session renamed"'

# zshfn also gives 64 for a name that it does not know, but without the usage.
new_case command-dashboard-usage
dashboard_command
rc=$?
assert 'the dashboard command gives the exit code of the function' eval \
  '((rc == 64)) &&
    is_lines "$dir/err.log" "usage: claude_factory_dashboard <plan>"'

print -r -- $'\n# Run: a driver that gives a result'

new_case result
STUB_RC=3 STUB_SESSION=factory-1 STUB_PANES=$'%0 \n%1 1\n%2 1'
STUB_RESULT='Halted: step 1.2 stayed red. 1 commit, $8.50. 3 things need you.'
run_window run
assert 'the notification gives the result line and the tmux session' \
  has_lines "$dir/notify.log" \
  "$STUB_RESULT See tmux session factory-1 (M-s)." \
  'Claude factory' 'repo (my-plan)'
assert 'Progress closes' has_lines "$dir/tmux.log" kill-pane -t %1
assert 'Live closes' has_lines "$dir/tmux.log" kill-pane -t %2
assert 'the Event log stays' lacks_lines "$dir/tmux.log" kill-pane -t %0
assert 'the window shows the report' has "$dir/window.log" 'stub report'
assert 'the window shows the commit' has "$dir/window.log" 'stub step commit'
assert 'a shell opens in the repository' has "$dir/shell.cwd" "$scratch_repo"
assert 'the result file is gone' [ ! -e "$dir/result" ]

print -r -- $'\n# Run: the record for the picker'

new_case record
STUB_PANES=$'%0 \n%1 1'
integer case_start=$EPOCHSECONDS
run_window run
integer case_end=$EPOCHSECONDS
assert 'the window writes the record of the run on its pane' records_run
assert 'the record has the time of the start' \
  eval '((case_start <= record_time && record_time <= case_end))'
assert 'the record of the run goes at the end' removes @hatch_run
assert 'the record of an agent goes at the end' removes @hatch
assert 'the record of an agent goes before Progress and Live close' eval \
  '[[ $(<"$dir/tmux.log") == *-u*@hatch$'\''\n'\''*kill-pane* ]]'
assert 'the record of the run goes after that' eval \
  '[[ $(<"$dir/tmux.log") == *kill-pane*-u*@hatch_run* ]]'

new_case no-pane
TMUX_PANE=''
run_window run
assert 'without a pane id, there is no record' lacks "$dir/tmux.log" @hatch
assert 'without a pane id, the driver works' \
  has "$dir/notify.log" "$STUB_RESULT"

new_case option-error
STUB_OPTION_RC=1
run_window run
assert 'a tmux that refuses the record stops nothing' eval \
  'has "$dir/tmux.log" @hatch_run && has "$dir/window.log" "stub report" &&
    has "$dir/notify.log" "$STUB_RESULT" &&
    lacks "$dir/window.log" "stub tmux"'

print -r -- $'\n# Run: a driver that gives no result'

new_case usage-error
STUB_RC=2
run_window run
assert 'the notification gives the exit code' has "$dir/notify.log" \
  'The driver ended with exit code 2 and gave no result.'
assert 'the window shows the error' \
  has "$dir/window.log" 'unrecognized arguments'

new_case killed
STUB_RC=137 STUB_RESULT=''
run_window run
assert 'an empty result file is no result' has "$dir/notify.log" \
  'The driver ended with exit code 137 and gave no result.'

print -r -- $'\n# Run: the branch of the plan has earlier commits'

git branch plan-branch
git branch other HEAD~2
typeset subcommand
for subcommand in run queue; do
  new_case "resume-$subcommand"
  git switch -q other
  STUB_BRANCH=plan-branch
  run_window "$subcommand"
  assert "$subcommand: the window shows only the commit of this run" \
    [ "$(grep -c 'stub step commit' "$dir/window.log")" = 1 ]
done

print -r -- $'\n# Run: TERM'

new_case term
STUB_WAIT=1
run_window run
assert 'TERM reaches the driver' has "$dir/driver.signal" TERM
assert 'after TERM, the record of the run goes at the end' removes @hatch_run
assert 'after TERM, the record of an agent goes at the end' removes @hatch
assert 'the notification says stopped' \
  has "$dir/notify.log" 'Stopped: the stub got TERM.'

new_case term-at-record
STUB_PANES=$'%0 \n%1 1\n%2 1' STUB_WAIT=1 STUB_RECORD_TERM=1
start_window
assert 'a TERM that comes with the record reaches the driver' \
  wait_until has "$dir/driver.signal" TERM
assert 'the launcher is still there after it' waits_for_key
send_key q
assert 'the launcher ends after q' end_window

print -r -- $'\n# Run: HUP, as from tmux kill-session'

new_case hup
STUB_WAIT=1
run_window run HUP
assert 'HUP to the window gives the driver a TERM' \
  has "$dir/driver.signal" TERM
assert 'after HUP, the record of the run goes at the end' removes @hatch_run
assert 'after HUP, the record of an agent goes at the end' removes @hatch
assert 'the notification says stopped' \
  has "$dir/notify.log" 'Stopped: the stub got TERM.'
assert 'the notification names no session that is gone' \
  lacks "$dir/notify.log" 'tmux session'

print -r -- $'\n# After the end: the launcher waits for a key'

typeset three_panes=$'%0 \n%1 1\n%2 1'

new_case wait-q
STUB_PANES=$three_panes
start_window
assert 'the launcher waits for a key' waits_for_key
assert 'Progress and Live stay open until a key' eval \
  'lacks "$dir/tmux.log" kill-pane && lacks "$dir/tmux.log" kill-session'
assert 'the notification does not wait for a key' \
  has "$dir/notify.log" "$STUB_RESULT"
assert 'the window says what the two keys do' eval \
  'has "$dir/window.log" $'\''\nq closes'\'' &&
    has "$dir/window.log" $'\''\nEnter closes'\'
assert 'the Event log gets the focus' \
  has_lines "$dir/tmux.log" select-pane -t %0
assert 'the record of the run is idle until a key' eval \
  'records_idle && ! removes @hatch_run'
assert 'without a terminal, stty only reads the mode' \
  is_lines "$dir/stty.log" -g
send_key q
assert 'the launcher ends after q' end_window
assert 'q closes the session' eval 'closes_session && no_shell'

# The driver ends in a later second than it started, so that the two times
# differ.
new_case wait-idle-time
STUB_PANES=$three_panes STUB_WAIT=1
start_window
assert 'the driver works' wait_until [ -e "$dir/driver.ready" ]
integer driver_works=$EPOCHSECONDS
wait_until eval '((EPOCHSECONDS > driver_works))'
integer driver_end=$EPOCHSECONDS
: >"$dir/driver.go"
assert 'the launcher waits for a key' waits_for_key
assert 'the idle record has the time of the end' eval 'records_idle &&
  ((driver_end <= idle_time && idle_time <= EPOCHSECONDS))'
send_key q
assert 'the launcher ends after q' end_window

new_case wait-copy-mode
STUB_PANES=$three_panes STUB_FOCUS=$'0 0\n0 0\n1 1'
start_window
assert 'the launcher waits for a key' waits_for_key
assert 'a pane in copy mode keeps the focus' \
  lacks "$dir/tmux.log" select-pane
send_key q
assert 'the launcher ends after q' end_window

new_case wait-no-id
STUB_PANES=$three_panes STUB_SESSION_ID=''
start_window
assert 'the launcher waits for a key' waits_for_key
send_key q
assert 'the launcher ends after q' end_window
assert 'q closes no session when tmux gives no id' eval \
  'lacks "$dir/tmux.log" kill-session && no_shell'

typeset key_name
typeset -A enter_keys=(newline $'\n' carriage-return $'\r')
for key_name in newline carriage-return; do
  new_case "wait-$key_name"
  STUB_PANES=$three_panes
  start_window
  assert "$key_name: the launcher waits for a key" waits_for_key
  send_key "$enter_keys[$key_name]"
  assert "$key_name: the launcher ends" end_window
  assert "$key_name: Enter closes both views and starts the shell" eval \
    'has_lines "$dir/tmux.log" kill-pane -t %1 &&
      has_lines "$dir/tmux.log" kill-pane -t %2 &&
      lacks_lines "$dir/tmux.log" kill-pane -t %0 &&
      has "$dir/shell.cwd" "$scratch_repo" &&
      lacks "$dir/tmux.log" kill-session'
  assert "$key_name: the record of the run goes" removes @hatch_run
done

new_case wait-other-key
STUB_PANES=$three_panes
start_window
assert 'the launcher waits for a key' waits_for_key
typeset key
for key in x $'\x03' $'\x04'; do
  send_key "$key"
  assert "another key does nothing: ${(V)key}" eval 'waits_for_key &&
    lacks "$dir/tmux.log" kill-pane && lacks "$dir/tmux.log" kill-session'
done
send_key q
assert 'the launcher ends after q' end_window
assert 'q still closes the session' eval 'closes_session && no_shell'

new_case wait-early-key
STUB_PANES=$three_panes STUB_WAIT=1
start_window
assert 'the driver works' wait_until [ -e "$dir/driver.ready" ]
send_key q
: >"$dir/driver.go"
assert 'a key from before the text does not count' waits_for_key
send_key $'\n'
assert 'the launcher ends after Enter' end_window
assert 'then Enter starts the shell' eval \
  'has "$dir/shell.cwd" "$scratch_repo" &&
    lacks "$dir/tmux.log" kill-session'

new_case wait-end-of-stdin
STUB_PANES=$three_panes
start_window
assert 'the launcher waits for a key' waits_for_key
close_stdin
assert 'the launcher ends with stdin' end_window
assert 'the end of stdin counts as Enter' eval \
  'has_lines "$dir/tmux.log" kill-pane -t %1 &&
    has_lines "$dir/tmux.log" kill-pane -t %2 &&
    has "$dir/shell.cwd" "$scratch_repo" &&
    lacks "$dir/tmux.log" kill-session'

new_case wait-no-pane
STUB_PANES=$three_panes TMUX_PANE=''
start_window
assert 'the launcher ends without a key' end_window
assert 'without a pane id, the launcher does not wait' eval \
  'has "$dir/shell.cwd" "$scratch_repo" &&
    lacks "$dir/tmux.log" select-pane &&
    lacks "$dir/tmux.log" kill-pane && lacks "$dir/tmux.log" kill-session'

new_case wait-no-pane-early-key
STUB_PANES=$three_panes STUB_WAIT=1 TMUX_PANE=''
start_window
assert 'the driver works' wait_until [ -e "$dir/driver.ready" ]
send_key $'ls\n'
read_keys_left
assert 'the test can see keys that nothing has read' \
  [ "$keys_left" = $'ls\n' ]
send_key $'ls\n'
: >"$dir/driver.go"
assert 'the shell starts' wait_until [ -e "$dir/shell.cwd" ]
read_keys_left
assert 'without a pane id, the shell gets no key from the time of the run' \
  [ -z "$keys_left" ]
assert 'the launcher ends without a key' end_window

print -r -- $'\n# After the end: signals'

new_case wait-term
STUB_PANES=$three_panes
start_window
assert 'the launcher waits for a key' waits_for_key
kill -TERM "$launcher"
assert 'the launcher ends after TERM' end_window
assert 'TERM during the wait closes the session' eval \
  'closes_session && no_shell'

new_case wait-hup
STUB_PANES=$three_panes
start_window
assert 'the launcher waits for a key' waits_for_key
kill -HUP "$launcher"
assert 'HUP during the wait ends the launcher' eval 'end_window && no_shell'

new_case wait-term-before
STUB_PANES=$three_panes STUB_NOTIFY_TERM=1
start_window
assert 'a TERM before the wait closes nothing' eval 'waits_for_key &&
  has "$dir/notify.log" "$STUB_RESULT" &&
  lacks "$dir/tmux.log" kill-pane && lacks "$dir/tmux.log" kill-session'
send_key q
assert 'the launcher ends after q' end_window

new_case wait-term-during-run
STUB_PANES=$three_panes STUB_WAIT=1
start_window
assert 'the driver works' wait_until [ -e "$dir/driver.ready" ]
kill -TERM "$launcher"
assert 'the dashboard also stays after a TERM during the run' eval \
  'waits_for_key && has "$dir/driver.signal" TERM &&
    lacks "$dir/tmux.log" kill-pane && lacks "$dir/tmux.log" kill-session'
send_key q
assert 'the launcher ends after q' end_window

print -r -- $'\n# After the end: the mode of the terminal'

new_case wait-tty
STUB_PANES=$three_panes STUB_TTY=stub-state
start_window
assert 'the launcher waits for a key' waits_for_key
typeset last_stty
read_last_stty
assert 'the terminal gives one key at a time, and does not show it' eval \
  '[[ " $last_stty " == *" -icanon "* &&
    " $last_stty " == *" -echo "* &&
    " $last_stty " == *" min 1 "* ]]'
assert 'Ctrl-C stays a key during the wait' eval \
  'has_lines "$dir/stty.log" -isig && lacks "$dir/stty.log" " isig" &&
    lacks_lines "$dir/stty.log" isig && lacks "$dir/stty.log" stub-state'
send_key $'\n'
assert 'the launcher ends after Enter' end_window
read_last_stty
assert 'the shell gets the old mode of the terminal' eval \
  '[[ $last_stty == stub-state ]] && ! no_shell'

print -r -- $'\n# The dashboard: the views that are missing'

# dashboard_case <name>: a run of my-plan works in the pane %0 of the scratch
# repository. Its user has renamed the session. The next new pane is %20.
function dashboard_case() {
  new_case "dashboard-$1"
  STUB_FIRST_PANE=20 STUB_SESSION=renamed
  STUB_ALL_PANES=$'%0 my-plan\n%1 \n%2 '
  STUB_OPTIONS="%0 @factory_root $scratch_repo"
  STUB_OPTIONS+=$'\n%0 @hatch_run claude-factory|busy|1||zsh'
}

# dashboard <folder> <argument>...: runs claude_factory_dashboard from the
# folder.
function dashboard() {
  (cd -- "$1" && claude_factory_dashboard "${(@)argv[2,-1]}") \
    </dev/null >"$dir/out.log" 2>"$dir/err.log"
}

# splits <number>: the command split a pane so many times.
function splits() {
  [[ $(grep -c '^split-window$' "$dir/tmux.log") == $1 ]]
}

# opened <view> <new pane> <split pane> <flag>...: the command split the pane
# with these flags, and gave the new pane its title and its two options.
function opened() {
  local view=$1 new=$2 from=$3
  shift 3
  has_lines "$dir/tmux.log" split-window -d "$@" -P -F '#{pane_id}' \
    -t "$from" -c "$scratch_repo" &&
    has_lines "$dir/tmux.log" select-pane -t "$new" -T "$view" &&
    has_lines "$dir/tmux.log" set-option -p -t "$new" @overnight_watch 1 &&
    has_lines "$dir/tmux.log" set-option -p -t "$new" @factory_view "$view"
}

# says <text>: the output is the line with this text, and then the way there.
function says() {
  is_lines "$dir/out.log" \
    "claude_factory_dashboard: $1 in tmux session renamed" \
    "Go there: M-s, or outside tmux: tmux attach -t '=renamed'" &&
    [[ ! -s $dir/err.log ]]
}

# fails_with <exit code> <line>...: the command failed with the code, and
# stderr has these lines and no other.
function fails_with() {
  ((rc == $1)) && is_lines "$dir/err.log" "${(@)argv[2,-1]}" &&
    [[ ! -s $dir/out.log ]]
}

dashboard_case live-closed
STUB_VIEWS=$'%1 0 Progress\n%0 0 '
dashboard "$scratch_repo/sub" my-plan
rc=$?
assert 'Live is closed, the command opens it' eval '((rc == 0)) && splits 1 &&
  opened Live %20 %1 -h -l 55% && says "opened Live"'
assert 'the command looks for the views in the window of the Event log' \
  has_lines "$dir/tmux.log" list-panes -t %0
open_view 20
assert 'the new Live watches the plan as it happens' \
  is_lines "$dir/watch.args" watch my-plan --live
# The list of the panes has the new one, with the mark that the command gave it.
STUB_PANES=$'%1 1\n%0 \n%20 '
if has_lines "$dir/tmux.log" set-option -p -t %20 @overnight_watch 1; then
  STUB_PANES+=1
fi
run_window run
assert 'Enter closes a view that the command opened' eval \
  'has_lines "$dir/tmux.log" kill-pane -t %20 &&
    has_lines "$dir/tmux.log" kill-pane -t %1 &&
    lacks_lines "$dir/tmux.log" kill-pane -t %0'

dashboard_case progress-closed
STUB_VIEWS=$'%2 0 Live\n%0 0 '
dashboard "$scratch_repo" my-plan
rc=$?
assert 'Progress is closed, the command opens it' eval '((rc == 0)) &&
  splits 1 && opened Progress %20 %2 -h -b -l 45% && says "opened Progress"'
open_view 20
assert 'the new Progress watches the plan' \
  is_lines "$dir/watch.args" watch my-plan

dashboard_case both-closed
STUB_VIEWS='%0 0 '
dashboard "$scratch_repo" my-plan
rc=$?
assert 'both are closed' eval '((rc == 0)) && splits 2 &&
  opened Progress %20 %0 -v -b -l 80% && opened Live %21 %20 -h -l 55% &&
  says "opened Progress and Live"'
assert 'the command moves no client' eval \
  'lacks "$dir/tmux.log" switch-client && lacks "$dir/tmux.log" attach &&
    lacks "$dir/tmux.log" select-window'

dashboard_case both-open
STUB_VIEWS=$'%1 0 Progress\n%2 0 Live\n%0 0 '
dashboard "$scratch_repo" my-plan
rc=$?
assert 'both are open' eval '((rc == 0)) && splits 0 &&
  lacks "$dir/tmux.log" kill-pane && says "Progress and Live are open"'

dashboard_case quoted-name
STUB_VIEWS=$'%1 0 Progress\n%2 0 Live\n%0 0 '
STUB_SESSION="my plan's run"
dashboard "$scratch_repo" my-plan
assert 'the printed attach command works for a name with a space and a quote' \
  printed attach "$dir/out.log" "$STUB_SESSION"

dashboard_case dead
STUB_VIEWS=$'%1 0 Progress\n%2 1 Live\n%0 0 '
dashboard "$scratch_repo" my-plan
rc=$?
assert 'a dead view is replaced' eval '((rc == 0)) && splits 1 &&
  opened Live %20 %1 -h -l 55% && says "opened Live" &&
  [[ $(<"$dir/tmux.log") == *$'\''kill-pane\n-t\n%2\n'\''*split-window* ]]'

# gives_focus <pane>: the last tmux command gave the focus to the pane. The
# select-pane that sets a title has more words.
function gives_focus() {
  [[ $(<"$dir/tmux.log") == *$'\nselect-pane\n-t\n'"$1" ]]
}

# The last field of a pane is 1 when it has the focus.
dashboard_case dead-focus
STUB_VIEWS=$'%1 0 Progress 0\n%2 1 Live 1\n%0 0  0'
dashboard "$scratch_repo" my-plan
rc=$?
assert 'the new view takes the focus of a dead one' eval '((rc == 0)) &&
  opened Live %20 %1 -h -l 55% && gives_focus %20'

dashboard_case dead-no-focus
STUB_VIEWS=$'%1 0 Progress 0\n%2 1 Live 0\n%0 0  1'
dashboard "$scratch_repo" my-plan
rc=$?
assert 'the new view takes no focus when the dead one had none' eval \
  '((rc == 0)) && opened Live %20 %1 -h -l 55% && ! gives_focus %20'

dashboard_case queue
STUB_VIEWS=$'%2 0 Live\n%0 0 '
STUB_ALL_PANES="%0 plan-a ${(q)plan_folder} plan-c"
dashboard "$scratch_repo" 'my plan'
rc=$?
assert 'a plan of a queue finds the queue' eval '((rc == 0)) && splits 1 &&
  opened Progress %20 %2 -h -b -l 45%'
open_view 20
assert 'the new view watches each plan of the queue' \
  is_lines "$dir/watch.args" watch plan-a "$plan_folder" plan-c

dashboard_case queue-path
STUB_VIEWS=$'%1 0 Progress\n%0 0 '
STUB_ALL_PANES="%0 plan-a ${(q)plan_folder} plan-c"
dashboard "$plan_folder" plan.md
rc=$?
assert 'a path finds the queue too' eval '((rc == 0)) && splits 1'
open_view 20
assert 'the new Live watches each plan of the queue' \
  is_lines "$dir/watch.args" watch plan-a "$plan_folder" plan-c --live

dashboard_case home-expanded
STUB_VIEWS=$'%1 0 Progress\n%0 0 '
STUB_ALL_PANES="%0 ${(q)scratch_home}/plan.md"
HOME=$scratch_home dashboard "$scratch_repo" '~/plan.md'
rc=$?
assert 'a path with a ~ finds the run of the expanded path' eval \
  '((rc == 0)) && splits 1 && opened Live %20 %1 -h -l 55%'

dashboard_case home-typed
STUB_VIEWS=$'%1 0 Progress\n%0 0 '
STUB_ALL_PANES='%0 \~/plan.md'
HOME=$scratch_home dashboard "$scratch_repo" scratch-home
rc=$?
assert 'the name of the home folder finds the run of a path with a ~' eval \
  '((rc == 0)) && splits 1 && opened Live %20 %1 -h -l 55%'

# The command has the repository in the variable repo_root when it reads the
# recorded plans.
dashboard_case home-variable
STUB_VIEWS=$'%1 0 Progress\n%0 0 '
STUB_ALL_PANES='%0 \~repo_root/plan.md'
dashboard "$scratch_repo" '~repo_root/plan.md'
rc=$?
assert 'a ~ with the name of a variable of the command finds its run' eval \
  '((rc == 0)) && splits 1 && opened Live %20 %1 -h -l 55%'

dashboard_case ended
STUB_VIEWS=$'%1 0 Progress\n%0 0 '
STUB_OPTIONS=${STUB_OPTIONS/busy/idle}
dashboard "$scratch_repo" my-plan
rc=$?
assert 'the command opens a view after the run has ended' eval \
  '((rc == 0)) && opened Live %20 %1 -h -l 55%'

print -r -- $'\n# The dashboard: which one it is'

dashboard_case no-record
STUB_ALL_PANES=$'%0 \n%1 \n%2 '
typeset no_dashboard='claude_factory_dashboard: no dashboard for my-plan;'
no_dashboard+=' to watch it here: claude_factory watch my-plan'
dashboard "$scratch_repo" my-plan
rc=$?
assert 'a session without the record is not found' \
  eval 'fails_with 1 "$no_dashboard" && splits 0'

dashboard_case outside
STUB_VIEWS=$'%1 0 Progress\n%0 0 '
dashboard "$scratch" my-plan
rc=$?
assert 'outside a repo, one dashboard is found' eval \
  '((rc == 0)) && opened Live %20 %1 -h -l 55%'

# dashboards <pane> <root> <busy or idle>...: the server has these dashboards
# of my-plan, each with its views closed.
function dashboards() {
  STUB_ALL_PANES='' STUB_OPTIONS='' STUB_VIEWS=''
  local pane root state
  for pane root state in "$@"; do
    STUB_ALL_PANES+="$pane my-plan"$'\n'
    STUB_OPTIONS+="$pane @factory_root $root"$'\n'
    STUB_OPTIONS+="$pane @hatch_run claude-factory|$state|1||zsh"$'\n'
  done
}

dashboard_case busy
dashboards %3 "$scratch_repo" idle %5 "$scratch_repo" busy \
  %8 "$scratch_repo" idle
dashboard "$scratch_repo" my-plan
assert 'the run that works wins' opened Progress %20 %5 -v -b -l 80%

# As text, %9 would come after %10.
dashboard_case newest
dashboards %9 "$scratch_repo" idle %10 "$scratch_repo" idle \
  %3 "$scratch_repo" idle
dashboard "$scratch_repo" my-plan
assert 'the newest wins' opened Progress %20 %10 -v -b -l 80%

dashboard_case this-repo
dashboards %3 "$scratch_repo" idle %5 /other/repo busy
dashboard "$scratch_repo/sub" my-plan
assert 'only the dashboard of this repo counts' \
  opened Progress %20 %3 -v -b -l 80%

dashboard_case other-repo
dashboards %5 /other/repo busy
dashboard "$scratch_repo" my-plan
rc=$?
assert 'a dashboard of another repo alone is not found' \
  eval 'fails_with 1 "$no_dashboard" && splits 0'

dashboard_case two-repos
dashboards %3 "$scratch_repo" idle %5 /other/repo busy %6 /other/repo idle
dashboard "$scratch" my-plan
rc=$?
typeset several='claude_factory_dashboard: my-plan has a dashboard in several'
several+=' repos; run it in one of:'
assert 'two repos outside a repo' eval \
  'fails_with 1 "$several" "$scratch_repo" /other/repo && splits 0'

print -r -- $'\n# The dashboard: errors'

typeset usage='usage: claude_factory_dashboard <plan>'
dashboard_case no-argument
dashboard "$scratch_repo"
rc=$?
assert 'no argument gives the usage and 64' fails_with 64 "$usage"

dashboard_case two-arguments
dashboard "$scratch_repo" my-plan other-plan
rc=$?
assert 'two arguments give the usage and 64' fails_with 64 "$usage"
assert 'the usage runs no tmux command' [ ! -e "$dir/tmux.log" ]

dashboard_case no-dashboard
dashboard "$scratch_repo" sub/other-plan
rc=$?
assert 'no dashboard gives the other way to watch' fails_with 1 \
  "${no_dashboard//my-plan/sub/other-plan}"

dashboard_case no-server
STUB_LIST_RC=1
dashboard "$scratch_repo" my-plan
rc=$?
assert 'no tmux server is no dashboard' fails_with 1 "$no_dashboard"

typeset view
for view in Progress Live; do
  dashboard_case "no-split-$view"
  STUB_SPLIT_RC=1
  # The other view is there.
  STUB_VIEWS="%1 0 ${${(M)view:#Live}:+Progress}${${(M)view:#Progress}:+Live}"
  dashboard "$scratch_repo" my-plan
  rc=$?
  assert "a failed split names the view: $view" fails_with 1 \
    "claude_factory_dashboard: cannot open $view in tmux session renamed"
done

dashboard_case no-tmux
(path=() && claude_factory_dashboard my-plan) >"$dir/out.log" 2>"$dir/err.log"
rc=$?
assert 'no tmux gives 127' \
  fails_with 127 'claude_factory_dashboard: tmux not found'

dashboard_case no-pycli
(unfunction pycli_cmdline && claude_factory_dashboard my-plan) \
  >"$dir/out.log" 2>"$dir/err.log"
rc=$?
assert 'no pycli_cmdline gives 127' fails_with 127 \
  'claude_factory_dashboard: pycli_cmdline not found (pycli.zsh)'

print -r -- $'\n'"$((total - failures)) of $total assertions passed."
((failures == 0))
