#!/usr/bin/env zsh
# Tests for claude_overnight in dot_config/zsh/src/claude.zsh.tmpl: the option
# parse, the parse of the "Done when" section, and _claude_overnight_run with
# stub claude, zsh, caffeinate, tmux and notify. No real claude, tmux or
# notification starts.
#
#   zsh tools/claude-test/test_claude_overnight.zsh
#
# The scratch folder stays in $TMPDIR, so that you can look at the window
# output and the run files of each case. The script prints its path.

emulate -R zsh
setopt typeset_silent no_bg_nice

# The git config of the user can turn on core.fsmonitor. git then starts a
# daemon for the scratch repository, which stays after the test.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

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

# same <file> <text>: the file holds the text and a final newline.
function same() {
  [[ -r $1 && "$(<"$1")" == "$2" ]]
}

# The stub claude must get each flag together with its value.
function has_flag() {
  [[ $'\n'$(<"$1")$'\n' == *$'\n'"$2"$'\n'"$3"$'\n'* ]]
}

typeset scratch
scratch=$(mktemp -d "${TMPDIR:-/tmp}/claude_overnight-test.XXXXXX") || exit 1
print -r -- "Scratch folder: $scratch"

# Stub commands. Each stub records what it got under $STUB_DIR, the folder of
# the case that runs.
mkdir -p -- "$scratch/bin" "$scratch/zdotdir/src"

cat >"$scratch/bin/claude" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$STUB_DIR/claude.args"
cat >"$STUB_DIR/claude.stdin"
if [[ -n $STUB_SLEEP ]]; then
  exec sleep "$STUB_SLEEP"
fi
if [[ -n $STUB_OUTPUT ]]; then
  cat -- "$STUB_OUTPUT"
fi
exit "${STUB_RC:-0}"
EOF

# _claude_overnight_run ends with exec zsh -i, which would wait for input.
cat >"$scratch/bin/zsh" <<EOF
#!/usr/bin/env bash
if [[ \$1 == -i ]]; then
  exit 0
fi
exec "$real_zsh" "\$@"
EOF

print -r -- '#!/usr/bin/env bash' >"$scratch/bin/caffeinate"
chmod +x "$scratch/bin/claude" "$scratch/bin/zsh" "$scratch/bin/caffeinate"

cat >"$scratch/zdotdir/src/notify.zsh" <<'EOF'
function notify() {
  print -rl -- "$@" >"$STUB_DIR/notify.log"
}
EOF

path=("$scratch/bin" $path)
export ZDOTDIR=$scratch/zdotdir

function tmux() {
  return 0
}

chezmoi execute-template --file "$repo/dot_config/zsh/src/claude.zsh.tmpl" \
  >"$scratch/claude.zsh" || exit 1
source -- "$scratch/claude.zsh" || exit 1

print -r -- $'\n# The scratch repository'

assert 'git reads no config of the user or of the system' \
  [ "$(git var GIT_CONFIG_GLOBAL):$(git var GIT_CONFIG_SYSTEM)" = /dev/null: ]

# Claude Code does not trust this folder, so git cannot sign here.
typeset scratch_repo=$scratch/repo
mkdir -p -- "$scratch_repo"
cd -- "$scratch_repo" || exit 1
git init -q --initial-branch=work || exit 1
print -r -- seed >seed.txt
git add seed.txt || exit 1
GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid \
  GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid \
  git commit -q --no-gpg-sign -m seed || exit 1
typeset base
base=$(git rev-parse HEAD) || exit 1

# run_case <name> <claude output file> <claude exit code> <task text>
#   [<file> <claude sleep>]
# Runs _claude_overnight_run with a budget of 7 USD and sets REPLY to the
# folder of the case. The window output goes to window.log in that folder.
# With a file, the stub claude sleeps for <claude sleep> seconds, and the
# run gets TERM, as from ctrl-x in the picker, when the file exists. The file
# is relative to the folder of the case.
function run_case() {
  local dir=$scratch/cases/$1
  mkdir -p -- "$dir/run"
  print -r -- "$4" >"$dir/run/task.md"
  print -r -- 'The system prompt.' >"$dir/run/system-prompt.md"
  export STUB_DIR=$dir STUB_OUTPUT=$2 STUB_RC=$3 STUB_SLEEP=${6:-}
  (
    cd -- "$scratch_repo" &&
      _claude_overnight_run "$dir/run" "session-$1" "$base" work 7
  ) </dev/null >"$dir/window.log" 2>&1 &
  local pid=$!
  if [[ -n $5 ]]; then
    local -i tries=0
    while [[ ! -e $dir/$5 ]] && ((tries++ < 100)); do
      sleep 0.1
    done
    # The trap is set just after the job starts.
    sleep 1
    kill -TERM "$pid"
  fi
  wait "$pid"
  REPLY=$dir
}

print -r -- $'\n# Option parse'

REPLY='' reply=()
_claude_overnight_options
assert 'no option gives 20' [ "$?:$REPLY:${#reply}" = 0:20:0 ]

REPLY='' reply=()
_claude_overnight_options --max-budget-usd 5 'Fix the tests'
assert '--max-budget-usd 5 gives 5 and keeps the task' \
  [ "$?:$REPLY:${(j:|:)reply}" = '0:5:Fix the tests' ]

REPLY='' reply=()
_claude_overnight_options --max-budget-usd 2.50 task
assert '--max-budget-usd 2.50 gives 2.50' [ "$?:$REPLY" = 0:2.50 ]

_claude_overnight_options --max-budget-usd x task 2>/dev/null
assert 'refuses --max-budget-usd x' [ $? -ne 0 ]

_claude_overnight_options --max-budget-usd 2>/dev/null
assert 'refuses --max-budget-usd with no amount' [ $? -ne 0 ]

_claude_overnight_options --max-budget-usd 0 task 2>/dev/null
assert 'refuses --max-budget-usd 0' [ $? -ne 0 ]

_claude_overnight_options --max-budget 5 task 2>/dev/null
assert 'refuses an unknown option' [ $? -ne 0 ]

REPLY='' reply=()
_claude_overnight_options -- --verbose is broken
assert '-- ends the options' [ "$?:$REPLY:${(j:|:)reply}" = \
  '0:20:--verbose|is|broken' ]

print -r -- $'\n# "Done when" parse'

cat >"$scratch/done-when.md" <<'EOF'
# Task: parse test

- [ ] `echo before the section` passes.

## Done when

Some text that is not an item.

- [ ] `zsh -n a.zsh` passes.
- [x] `make test` passes
- [ ] `report.md` holds the text.
  - [ ] `indented command` passes.
- [ ] `two` `commands` passes.
### A deeper heading does not end the section
- [ ] `after the deeper heading` passes.

## Decisions made

- [ ] `echo after the section` passes.
EOF

typeset parsed
parsed=$(_claude_overnight_done_when "$scratch/done-when.md")
assert 'finds the commands and the other boxes of the section only' \
  [ "$parsed" = "$(print -rl -- \
    $'run\tzsh -n a.zsh' \
    $'run\tmake test' \
    $'skip\t`report.md` holds the text.' \
    $'skip\t`indented command` passes.' \
    $'skip\t`two` `commands` passes.' \
    $'run\tafter the deeper heading')" ]

print -r -- '# Task: no section' >"$scratch/no-section.md"
assert 'a task with no "Done when" section gives nothing' \
  [ -z "$(_claude_overnight_done_when "$scratch/no-section.md")" ]

print -r -- $'\n# Run: JSON with subtype "success", and three "Done when" lines'

cat >"$scratch/success.json" <<'EOF'
{"type":"result","subtype":"success","is_error":false,
 "result":"All done.\nSee the commits.","total_cost_usd":0.26696,
 "num_turns":12,"duration_ms":3723000,"session_id":"s1",
 "terminal_reason":"completed","permission_denials":[],
 "modelUsage":{"claude-opus-5-5":{},"claude-haiku-5-5":{}}}
EOF

typeset done_when_task
done_when_task=$(cat <<'EOF'
# Task: three checks

## Done when

- [ ] `test -f seed.txt && print -r -- passing-output` passes.
- [ ] `print -r -- failing-output; exit 3` passes.
- [ ] `report.md` holds the text.

## Do not

- [ ] `echo outside` passes.
EOF
)

run_case success "$scratch/success.json" 0 "$done_when_task"
typeset dir=$REPLY
assert 'claude gets --output-format json' \
  has_flag "$dir/claude.args" --output-format json
assert 'claude gets --max-budget-usd with the amount of the run' \
  has_flag "$dir/claude.args" --max-budget-usd 7
assert 'claude reads the task on stdin' same "$dir/claude.stdin" \
  "$done_when_task"
assert 'result.json keeps the full JSON' \
  same "$dir/run/result.json" "$(<"$scratch/success.json")"
assert 'report.md holds the .result text' \
  same "$dir/run/report.md" $'All done.\nSee the commits.'
assert 'the window shows the report' has "$dir/window.log" 'See the commits.'
assert 'the window shows the cost' has "$dir/window.log" '$0.27'
assert 'the window shows the budget' has "$dir/window.log" '$7 budget'
assert 'the window shows the turns' has "$dir/window.log" 'Turns: 12'
assert 'the window shows the time' has "$dir/window.log" 'Time: 1:02:03'
assert 'the window shows the models' has "$dir/window.log" \
  'Models: claude-haiku-5-5, claude-opus-5-5'
assert 'the window shows no denied calls' has "$dir/window.log" \
  'Denied calls: 0'
assert 'the window shows pass for the command that passes' \
  has "$dir/window.log" 'pass         test -f seed.txt'
assert 'the window shows fail for the command that fails' \
  has "$dir/window.log" 'fail         print -r -- failing-output; exit 3'
assert 'the window shows the exit code of the failed command' \
  has "$dir/window.log" 'exit code 3'
assert 'the window shows not checked for the line with no command' \
  has "$dir/window.log" 'not checked  `report.md` holds the text.'
assert 'no check runs from outside the section' \
  lacks "$dir/window.log" 'echo outside'
assert 'the passing command ran from the repository root' \
  has "$dir/run/checks/1.log" passing-output
assert 'the failing command wrote its output to checks/2.log' \
  has "$dir/run/checks/2.log" failing-output
assert 'the notification gives the count' has "$dir/notify.log" \
  'Finished with 0 new commits. 1 of 2 checks passed.'
assert 'the notification keeps the tmux session text' has "$dir/notify.log" \
  'The report is in tmux session'

print -r -- $'\n# Run: JSON with two denied calls'

cat >"$scratch/denials.json" <<'EOF'
{"type":"result","subtype":"success","is_error":false,"result":"Done.",
 "total_cost_usd":1.5,"num_turns":3,"duration_ms":964,
 "permission_denials":[
   {"tool_name":"Bash","tool_use_id":"t1",
    "tool_input":{"command":"git push origin work","description":"Push"}},
   {"tool_name":"WebFetch"}],
 "modelUsage":{"claude-opus-5-5":{}}}
EOF

run_case denials "$scratch/denials.json" 0 '# Task: denials'
dir=$REPLY
assert 'the window counts the denied calls' has "$dir/window.log" \
  'Denied calls: 2'
assert 'the window shows the first denied call' has "$dir/window.log" \
  'Bash: git push origin work'
assert 'the window shows the denied call that has no tool_input' \
  has "$dir/window.log" '  WebFetch'
assert 'the window shows a cost with two decimals' has "$dir/window.log" \
  '$1.50'
assert 'the window shows a short time' has "$dir/window.log" 'Time: 0:00:00'

print -r -- $'\n# Run: JSON with is_error true and no .result'

cat >"$scratch/error.json" <<'EOF'
{"type":"result","subtype":"error_max_budget_usd","is_error":true,
 "total_cost_usd":7.01,"num_turns":40,"duration_ms":60000,
 "permission_denials":[],"modelUsage":{"claude-opus-5-5":{}}}
EOF

run_case error "$scratch/error.json" 1 '# Task: error'
dir=$REPLY
assert 'the window shows the subtype' has "$dir/window.log" \
  'error_max_budget_usd'
assert 'the window says that the JSON has no result text' \
  has "$dir/window.log" 'no result text'
assert 'the notification shows the subtype' has "$dir/notify.log" \
  'error_max_budget_usd'
assert 'the notification shows the exit code' has "$dir/notify.log" \
  'Stopped with exit code 1'
assert 'a task with no "Done when" section gives no count' \
  lacks "$dir/notify.log" 'checks passed'
assert 'a task with no "Done when" section runs no check' \
  [ ! -e "$dir/run/checks" ]

print -r -- $'\n# Run: output that is not JSON'

print -r -- 'Error: the API is down' >"$scratch/not-json.txt"
run_case not-json "$scratch/not-json.txt" 1 $'# Task: x\n\n## Done when\n\n- [ ] `true` passes.'
dir=$REPLY
assert 'report.md holds the output' same "$dir/run/report.md" \
  'Error: the API is down'
assert 'the window says that there is no JSON result' has "$dir/window.log" \
  'no JSON result'
assert 'the checks run as usual' has "$dir/window.log" 'pass         true'
assert 'the notification occurs with the count' has "$dir/notify.log" \
  'Stopped with exit code 1 after 0 new commits. 1 of 1 checks passed.'

print -r -- $'\n# Run: JSON with subtype "success" and no "Done when" section'

run_case no-section "$scratch/success.json" 0 '# Task: no section'
dir=$REPLY
assert 'the notification has no count' has "$dir/notify.log" \
  'Finished with 0 new commits. The report is in tmux session'
assert 'the window shows no checks' lacks "$dir/window.log" '--- checks'

print -r -- $'\n# Run: stopped while claude works'

typeset two_checks_task
two_checks_task=$(cat <<'EOF'
# Task: stop

## Done when

- [ ] `sleep 30` passes.
- [ ] `true` passes.
EOF
)

run_case stop-claude '' 0 "$two_checks_task" claude.args 30
dir=$REPLY
assert 'no check runs after a stop' has "$dir/window.log" \
  'not run      sleep 30'
assert 'the next check does not run either' has "$dir/window.log" \
  'not run      true'
assert 'the notification goes out after a stop' has "$dir/notify.log" \
  'Stopped with exit code'
assert 'the notification counts the checks that did not run' \
  has "$dir/notify.log" '0 of 2 checks passed.'

print -r -- $'\n# Run: stopped while a check works'

run_case stop-check "$scratch/success.json" 0 \
  $'## Done when\n\n- [ ] `sleep 2; print late >late.txt` passes.\n- [ ] `true` passes.' \
  run/checks/1.log
dir=$REPLY
assert 'the stop ends the check that runs' has "$dir/window.log" \
  'fail         sleep 2; print late >late.txt  (stopped, checks/1.log)'
assert 'the check after it does not run' has "$dir/window.log" \
  'not run      true'
assert 'the notification goes out after a stop in a check' \
  has "$dir/notify.log" 'Finished with 0 new commits. 0 of 2 checks passed.'
sleep 2
assert 'the stopped check does not continue in the background' \
  [ ! -e "$scratch_repo/late.txt" ]

print -r -- $'\n'"$((total - failures)) of $total assertions passed."
((failures == 0))
