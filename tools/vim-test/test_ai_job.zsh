#!/usr/bin/env zsh
# Tests the job that sends a task to Claude and gives back its text. A false
# claude, which is first in PATH, takes the place of the real one.
# tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh ai_job

# It is a sh script, because zsh reads ~/.zshenv and loses the environment of
# the test. With FAKE_DEAF, it cannot be stopped. FAKE_ORDER tells if the exit
# or the end of the output comes first.
cat >"$scratch/bin/claude" <<'EOF'
#!/bin/sh
[ -z "$FAKE_DEAF" ] || trap '' TERM
printf '[%s]\n' "$@" >"$FAKE_DIR/args"
sleep "$FAKE_WAIT"
cat >"$FAKE_DIR/input"
answer() {
  printf '%s\n' "$FAKE_OUT"
  printf '%s\n' "$FAKE_ERR" >&2
}
case $FAKE_ORDER in
  exit) (sleep 0.3 && answer) & ;;
  output) answer && exec >&- 2>&- && sleep 0.3 ;;
  *) answer ;;
esac
exit "$FAKE_CODE"
EOF
chmod +x "$scratch/bin/claude"

export FAKE_DIR=$scratch FAKE_WAIT=0 FAKE_CODE=0 FAKE_DEAF='' FAKE_ORDER='' \
  FAKE_OUT='{"is_error": false, "result": "feat: x"}' FAKE_ERR='a warning'

cat >"$scratch/job.vim" <<'EOF'
let g:seen = []

function! OnText(lines) abort
  call extend(g:seen, map(copy(a:lines), {_, line -> '|' .. line}))
endfunction

function! Start(key) abort
  call vimai#start(a:key, 'task', 'rules', ['one'], function('OnText'))
endfunction

" Does what an AI key does first.
function! Press(key) abort
  let l:text = execute('let l:is_free = vimai#is_free(a:key)')
  call add(g:seen, a:key .. (l:is_free ? ' may start' : ' may not start: ')
        \ .. trim(l:text))
endfunction

" Waits for the end of the job. No job has the key that this function uses, so
" it stops none. A message in each turn would fill the screen, and vim would
" then wait for a key.
function! Wait() abort
  for l:turn in range(200)
    silent let l:is_free = vimai#is_free('-')
    if l:is_free
      return
    endif
    sleep 50m
  endfor
  throw 'The job does not end'
endfunction

" Adds the text of the command line.
function! Look() abort
  let l:cells = map(range(1, &columns), {_, col -> screenstring(&lines, col)})
  call add(g:seen, 'command line: ' .. trim(join(l:cells, '')))
endfunction

" Adds the number of files in the temporary folder of vim.
function! Count(when) abort
  let l:files = readdir(fnamemodify(tempname(), ':h'))
  call add(g:seen, a:when .. ': ' .. len(l:files))
endfunction

try
  source $CASE
catch
  call add(g:seen, v:exception)
endtry
let g:seen += filter(split(execute('messages'), "\n"),
      \ {_, line -> line =~# '^\%(Claude\|E\d\)'})
call writefile(g:seen, $SEEN)
qa!
EOF

# in_vim <lines of Vim script>
# Runs the lines with the functions of job.vim. Prints what they see, the
# answers with a `|` before each line, and then the messages that vim keeps.
function in_vim() {
  integer code
  rm -f -- "$scratch/seen" "$scratch/args" "$scratch/input"
  print -r -- "$1" >"$scratch/case.vim"
  CASE=$scratch/case.vim SEEN=$scratch/seen run_vim "$scratch/job.vim"
  code=$?
  if ((code != 0)); then
    print -ru2 -- "vim ended with $code: $(<"$scratch/vim.err")"
    return 1
  fi
  cat -- "$scratch/seen"
}

# same <expected> <actual>
# Tells if the texts are equal, and prints the difference. It gives diff two
# files, because a sandbox can refuse the /dev/fd of a process substitution.
function same() {
  [[ "$1" == "$2" ]] && return
  print -r -- "$1" >"$scratch/expected"
  print -r -- "$2" >"$scratch/actual"
  diff -- "$scratch/expected" "$scratch/actual"
}

function claude_gets_each_flag() {
  local seen
  local task=$'Write "this" in $HOME:\n\'`date`\' %'
  local rules=$'One\n\n--model opus'
  seen=$(TASK=$task RULES=$rules in_vim '
    call vimai#start("ac", $TASK, $RULES, ["one"], function("OnText"))
    call Wait()') || return
  same '|feat: x' "$seen" || return
  same "$(printf '[%s]\n' -p "$task" --model sonnet --effort low --safe-mode \
    --no-session-persistence --strict-mcp-config --output-format json \
    --system-prompt "$rules" --tools '')" "$(<"$scratch/args")"
}

function answer_comes_back_as_lines() {
  local seen
  seen=$(FAKE_OUT='{"result": "\n \n  one: é\n\n\"two\"\n\n"}' in_vim '
    call Start("ac")
    call Look()
    call Wait()
    call Look()') || return
  same "$(print -rl -- 'command line: Claude is writing...' \
    '|  one: é' '|' '|"two"' 'command line: ')" "$seen" || return
  seen=$(FAKE_ORDER=exit in_vim '
    call Start("ac")
    call Wait()') || return
  same '|feat: x' "$seen"
}

function large_input_arrives_whole() {
  local seen large=$scratch/large
  print -rl -- {1..5000}-${(l:45::x:)} >"$large"
  (($(wc -c <"$large") > 200 * 1024)) || return
  seen=$(LARGE=$large FAKE_WAIT=0.5 in_vim '
    let s:lines = readfile($LARGE)
    let s:start = reltime()
    call vimai#start("ac", "task", "rules", s:lines, function("OnText"))
    let s:seconds = reltimefloat(reltime(s:start))
    if s:seconds >= 0.3
      call add(g:seen, "vim stopped for " .. string(s:seconds) .. " seconds")
    endif
    call Wait()') || return
  same '|feat: x' "$seen" && cmp -- "$large" "$scratch/input"
}

# The second job starts at once, and the callbacks of the first one come while
# it runs. A deaf claude still gives its answer then.
function same_key_stops_the_job() {
  local seen deaf first=$scratch/first
  mkdir -- "$first" || return
  for deaf in 1 ''; do
    rm -f -- "$first/input"
    seen=$(FAKE_DEAF=$deaf FAKE_DIR=$first FAKE_WAIT=0.6 in_vim '
      call Start("ac")
      sleep 200m
      call Press("ac")
      call Press("ac")
      let $FAKE_DIR = fnamemodify($FAKE_DIR, ":h")
      let $FAKE_OUT = json_encode({"result": "second"})
      call Start("ac")
      sleep 800m
      call Wait()') || return
    same $'ac may not start: Claude is stopped\nac may start\n|second' \
      "$seen" || return
  done
  [[ ! -e $first/input ]]
}

function another_key_has_to_wait() {
  local seen
  seen=$(FAKE_WAIT=0.3 in_vim '
    call Start("ac")
    call Press("ae")
    call Wait()
    call Press("ae")') || return
  same $'ae may not start: Claude is still working\n|feat: x\nae may start' \
    "$seen"
}

# The timer of a job that ended must not stop the next one.
function slow_job_is_stopped() {
  local seen
  seen=$(FAKE_WAIT=30 in_vim '
    let g:vimai_timeout = 300
    call Start("ac")
    call Wait()
    sleep 200m
    call Press("ac")
    let g:vimai_timeout = 1000
    call Start("ac")
    call Wait()
    let $FAKE_WAIT = "0"
    call Start("ac")
    call Wait()
    let $FAKE_WAIT = "30"
    unlet g:vimai_timeout
    call Start("ac")
    sleep 1100m
    call Press("ac")') || return
  same "$(print -rl -- 'ac may start' '|feat: x' \
    'ac may not start: Claude is stopped' \
    'Claude did not answer in 0.3 seconds' \
    'Claude did not answer in 1 seconds')" "$seen"
}

# fails_with <message> <exit code> <output> <errors>
# Tells if the job shows only this message, and gives no answer.
function fails_with() {
  local seen
  seen=$(FAKE_CODE=$2 FAKE_OUT=$3 FAKE_ERR=$4 in_vim '
    call Start("ac")
    call Wait()') || return
  same "Claude: $1" "$seen"
}

function exit_code_is_a_failure() {
  fails_with 'no network' 1 '' $'\n \nno network\nmore' \
    && fails_with 'ended with exit code 3' 3 "$FAKE_OUT" '' \
    && FAKE_ORDER=output fails_with 'no network' 1 '' 'no network'
}

function error_in_the_json_is_a_failure() {
  local code
  for code in 0 1; do
    fails_with 'Not logged in' "$code" \
      '{"is_error": true, "result": "Not logged in\nmore"}' 'a warning' \
      || return
  done
  fails_with 'a warning' 1 '{"is_error": true}' 'a warning'
}

function not_json_is_a_failure() {
  local out
  for out in '' 'feat: x' '["feat: x"]' '{}' '{"result": 1}' '{"result": "f'; do
    fails_with 'the answer is not JSON' 0 "$out" 'a warning' || return
  done
}

function empty_answer_is_a_failure() {
  local out
  for out in '{"result": ""}' '{"result": "\n \n"}'; do
    fails_with 'the answer is empty' 0 "$out" 'a warning' || return
  done
}

# The last job does not start, because its task is not a text.
function no_file_stays_behind() {
  local seen
  seen=$(FAKE_WAIT=0.2 in_vim '
    call Count("before")
    call Start("ac")
    call Count("job")
    call Wait()
    call Count("answer")
    call Start("ac")
    call Press("ac")
    call Count("key")
    let g:vimai_timeout = 100
    call Start("ac")
    call Wait()
    call Count("timer")
    call vimai#start("ac", {}, "rules", ["one"], function("OnText"))
    call Press("ac")
    call Count("no job")') || return
  same "$(print -rl -- 'before: 0' 'job: 1' '|feat: x' 'answer: 0' \
    'ac may not start: Claude is stopped' 'key: 0' 'timer: 0' 'ac may start' \
    'no job: 0' 'Claude did not answer in 0.1 seconds')" "${seen%$'\n'*}" \
    || return
  [[ ${seen##*$'\n'} == 'Claude: E731: '* ]]
}

check 'Claude gets each flag' claude_gets_each_flag
check 'the answer comes back as lines' answer_comes_back_as_lines
check 'a large input arrives whole' large_input_arrives_whole
check 'the same key stops the job' same_key_stops_the_job
check 'another key has to wait' another_key_has_to_wait
check 'a slow job is stopped' slow_job_is_stopped
check 'an exit code is a failure' exit_code_is_a_failure
check 'an error in the JSON is a failure' error_in_the_json_is_a_failure
check 'text that is not JSON is a failure' not_json_is_a_failure
check 'an empty answer is a failure' empty_answer_is_a_failure
check 'no file stays behind' no_file_stays_behind
