#!/usr/bin/env zsh
# Tests for claude_factory_run in dot_config/zsh/src/claude.zsh, with stub
# claude_factory, zsh, caffeinate, tmux and notify. No real claude, tmux or
# notification starts.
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

typeset repo=${0:A:h:h:h}
typeset lib=$repo/dot_config/zsh/src/claude.zsh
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

typeset scratch
scratch=$(mktemp -d "${TMPDIR:-/tmp}/claude_factory_run-test.XXXXXX") || exit 1
scratch=${scratch:A}
print -r -- "Scratch folder: $scratch"

mkdir -p -- "$scratch/bin" "$scratch/zdotdir/src" "$scratch/cases"

# Each stub records what it got under $STUB_DIR, the folder of the case.
cat >"$scratch/claude_factory" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$STUB_DIR/$1.args"
pwd -P >"$STUB_DIR/$1.cwd"
printf '%s\n' "$STUB_ENV" >"$STUB_DIR/$1.env"
case $1 in
  validate)
    if [[ -n $STUB_FAULT ]]; then
      echo "$STUB_FAULT"
      exit 1
    fi
    echo 'plan.md: no fault'
    ;;
  status) echo 'stub status' ;;
  run)
    trap 'echo TERM >"$STUB_DIR/run.signal"; exit 4' TERM
    if [[ ${STUB_RC:-0} == 1 ]]; then
      echo 'claude_factory: the stub refuses' >&2
      exit 1
    fi
    if [[ -n $STUB_BRANCH ]]; then
      git switch -q "$STUB_BRANCH"
    fi
    git -c user.name=test -c user.email=test@example.invalid \
      commit -q --no-gpg-sign --allow-empty -m 'stub step commit'
    echo 'stub report'
    if [[ -n $STUB_WAIT ]]; then
      echo ready >"$STUB_DIR/run.ready"
      for ((i = 0; i < 100; i++)); do sleep 0.1; done
    fi
    exit "${STUB_RC:-0}"
    ;;
esac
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
# For the commands that start in a new shell, which has no tmux function.
cat >"$scratch/bin/tmux" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"$STUB_DIR/tmux-bin.log"
EOF
chmod +x "$scratch/claude_factory" "$scratch"/bin/*

cat >"$scratch/zdotdir/src/notify.zsh" <<'EOF'
function notify() {
  print -rl -- "$@" >"$STUB_DIR/notify.log"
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

# tmux.log gets each argument on a line. new-session.cmd and split-window.cmd
# hold the words after --, so that a test can run them.
function tmux() {
  print -rl -- "$@" >>"$STUB_DIR/tmux.log"
  if [[ $1 == (new-session|split-window) ]]; then
    print -rN -- "${(@)argv[${argv[(i)--]}+1,-1]}" >"$STUB_DIR/$1.cmd"
  fi
  return 0
}

source -- "$lib" || exit 1

typeset scratch_repo=$scratch/repo
mkdir -p -- "$scratch_repo/sub/my plan"
cd -- "$scratch_repo" || exit 1
git init -q --initial-branch=work || exit 1
git -c user.name=test -c user.email=test@example.invalid \
  commit -q --no-gpg-sign --allow-empty -m seed || exit 1

# new_case <name>: makes the folder of the case and clears the stub settings.
function new_case() {
  dir=$scratch/cases/$1
  mkdir -p -- "$dir"
  export STUB_DIR=$dir STUB_FAULT='' STUB_RC=0 STUB_WAIT='' STUB_BRANCH=''
}

# launch <folder> <argument>...: runs claude_factory_run from the folder.
function launch() {
  (cd -- "$1" && claude_factory_run "${(@)argv[2,-1]}") \
    </dev/null >"$dir/launch.log" 2>&1
}

# run_window [<signal>]: runs _claude_factory_run as the tmux window would, and
# sends the signal (TERM) to it when STUB_WAIT is set and the stub driver works.
function run_window() {
  (
    cd -- "$scratch_repo" &&
      _claude_factory_run my-plan \
        "$(pycli_cmdline claude_factory run my-plan)"
  ) </dev/null >"$dir/window.log" 2>&1 &
  local pid=$!
  if [[ -n $STUB_WAIT ]]; then
    local -i tries=0
    while [[ ! -e $dir/run.ready ]] && ((tries++ < 100)); do
      sleep 0.1
    done
    kill -"${1:-TERM}" "$pid"
  fi
  wait "$pid"
}

typeset dir
integer rc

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

print -r -- $'\n# Launch: a plan with faults'

new_case faults
STUB_FAULT='plan.md:7: the step has no check'
launch "$scratch_repo" my-plan
rc=$?
assert 'the launcher fails' [ $rc -eq 1 ]
assert 'the faults show' has "$dir/launch.log" "$STUB_FAULT"
assert 'no tmux command ran' [ ! -e "$dir/tmux.log" ]
assert 'the driver did not run' [ ! -e "$dir/run.args" ]

print -r -- $'\n# Launch: a correct plan'

new_case launch
STUB_WAIT=1
zmodload zsh/datetime
float start=$EPOCHREALTIME
launch "$scratch_repo/sub" my-plan --run-usd 60 --stop-at 06:30
rc=$?
assert 'the launcher succeeds' [ $rc -eq 0 ]
assert 'the launcher returns at once' eval '((EPOCHREALTIME - start < 5))'
assert 'validate gets the plan' has_lines "$dir/validate.args" validate my-plan
assert 'the driver does not run in the foreground' [ ! -e "$dir/run.args" ]
assert 'the session starts in the repository root' \
  has_lines "$dir/tmux.log" -c "$scratch_repo" --
typeset session
session=$(grep -m1 '^factory-' "$dir/tmux.log")
assert 'the session name is factory-<YYYYMMDD-HHMMSS>' \
  eval '[[ $session == factory-[0-9](#c8)-[0-9](#c6) ]]'
assert 'the session gets the @hatch_dedicated mark' has_lines \
  "$dir/tmux.log" set-option -t "=$session:" @hatch_dedicated claude
assert 'the session gets detach-on-destroy' has_lines \
  "$dir/tmux.log" set-option -t "=$session:" detach-on-destroy on
assert 'the progress pane gets the @overnight_watch mark' has_lines \
  "$dir/tmux.log" @overnight_watch 1

# The recorded words, in a new shell without the functions of this script.
STUB_WAIT=''
typeset -a words
words=("${(@0)$(<"$dir/new-session.cmd")}")
(cd -- "$scratch_repo" && "${(@)words[1,-2]}") </dev/null >"$dir/window.log" 2>&1
assert 'the window starts the driver with the plan and the flags' \
  [ "$(<"$dir/run.args")" = \
  "$(print -rl -- run my-plan --run-usd 60 --stop-at 06:30)" ]
assert 'the driver gets the assignments of pycli_cmdline' \
  has "$dir/run.env" set
assert 'the driver runs in the repository root' \
  [ "$(<"$dir/run.cwd")" = "$scratch_repo" ]
words=("${(@0)$(<"$dir/split-window.cmd")}")
"${(@)words[1,-2]}" </dev/null >"$dir/watch.log" 2>&1
assert 'the progress pane follows the status of the plan' \
  has_lines "$dir/status.args" status my-plan --follow
assert 'the progress pane shows the status' has "$dir/watch.log" 'stub status'

# printed <word>: runs the `tmux <word> ...` command that the launcher printed,
# as if the user typed it. The stub tmux records what it gets.
function printed() {
  local line
  line=$(grep -o "tmux $1 -t [^ ,;\"]*" "$dir/launch.log") || return 1
  : >"$dir/tmux.log"
  eval "$line" 2>>"$dir/printed.log" &&
    has_lines "$dir/tmux.log" "$1" -t "$session"
}
assert 'the printed attach command works in zsh' printed attach
assert 'the printed kill-session command works in zsh' printed kill-session

print -r -- $'\n# Launch: words that a shell would change'

new_case words
typeset odd="it's a \$HOME *; plan"
launch "$scratch_repo" "$odd" --run-usd '1 "2" $3'
words=("${(@0)$(<"$dir/new-session.cmd")}")
(cd -- "$scratch_repo" && "${(@)words[1,-2]}") </dev/null >"$dir/window.log" 2>&1
assert 'the driver gets them unchanged' [ "$(<"$dir/run.args")" = \
  "$(print -rl -- run "$odd" --run-usd '1 "2" $3')" ]
words=("${(@0)$(<"$dir/split-window.cmd")}")
"${(@)words[1,-2]}" </dev/null >"$dir/watch.log" 2>&1
assert 'the progress pane gets them unchanged' \
  has_lines "$dir/status.args" status "$odd" --follow
assert 'the subtitle holds the plan' has "$dir/notify.log" "repo ($odd)"

print -r -- $'\n# Launch: a relative path with a space'

new_case path
launch "$scratch_repo/sub" 'my plan'
assert 'the path becomes absolute' \
  has_lines "$dir/validate.args" validate "$scratch_repo/sub/my plan"

print -r -- $'\n# Run: the result of each exit code'

typeset code text
for code text in 0 'Completed with 1 new commits.' \
  3 'Halted after 1 new commits.' 4 'Stopped after 1 new commits.' \
  7 'Ended with exit code 7 after 1 new commits.'; do
  new_case "exit-$code"
  STUB_RC=$code
  run_window
  assert "exit code $code: the notification says '$text'" \
    has "$dir/notify.log" "$text"
  assert "exit code $code: the title and the subtitle" \
    has_lines "$dir/notify.log" 'Claude factory' 'repo (my-plan)'
  assert "exit code $code: the window shows the report and the commit" \
    eval 'has "$dir/window.log" "stub report" &&
      has "$dir/window.log" "stub step commit"'
  assert "exit code $code: a shell opens in the repository" \
    has "$dir/shell.cwd" "$scratch_repo"
done

new_case exit-1
STUB_RC=1
run_window
assert 'exit code 1: the notification says that the run did not start' \
  has "$dir/notify.log" 'The run did not start.'
assert 'exit code 1: the notification gives no commits' \
  lacks "$dir/notify.log" 'new commits'
assert 'exit code 1: the window shows the reason' \
  has "$dir/window.log" 'the stub refuses'

print -r -- $'\n# Run: the driver switches to a branch with earlier commits'

git branch plan-branch
git switch -q --detach HEAD~2
git switch -q -c other
new_case resume
STUB_BRANCH=plan-branch
run_window
assert 'only the commit of this run counts' \
  has "$dir/notify.log" 'Completed with 1 new commits.'

print -r -- $'\n# Run: TERM'

new_case term
STUB_WAIT=1
run_window
assert 'TERM reaches the driver' has "$dir/run.signal" TERM
assert 'the notification says stopped' \
  has "$dir/notify.log" 'Stopped after 1 new commits.'

print -r -- $'\n# Run: HUP, as from tmux kill-session'

new_case hup
STUB_WAIT=1
run_window HUP
assert 'HUP to the window gives the driver a TERM' has "$dir/run.signal" TERM
assert 'the notification says stopped' \
  has "$dir/notify.log" 'Stopped after 1 new commits.'
# The stub tmux gives no session name, as tmux does for a killed session.
assert 'the notification names no session that is gone' \
  lacks "$dir/notify.log" 'tmux session'

print -r -- $'\n'"$((total - failures)) of $total assertions passed."
((failures == 0))
