# shellcheck shell=bash
# filetype=sh

# Agent teams are experimental and off by default. Turning them on in
# settings.json would be the obvious move, but it has a side effect worth
# avoiding: while teams are enabled, *any* subagent Claude names launches as a
# full teammate - a separate Claude instance inheriting this config's Opus and
# xhigh effort - so a team can form during ordinary delegation you never framed
# as team work. Opt in per session instead, and leave the global default alone.
#
# teammateMode is already "auto" in settings.json, so a team started this way
# lands in tmux split panes when you are inside tmux, and falls back to the
# in-process agent panel when you are not. Nothing else to pass.
#
#   claude_team                    # one session with teams enabled
#   claude_team --resume           # any claude flag passes straight through
#
# `command` rather than a bare call so this keeps working if claude ever picks
# up an alias elsewhere in the config.
function claude_team() {
  CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1 command claude "$@"
}

# Start a coding task that Claude Code works on while you are away. The run is
# headless (claude -p) and in auto mode, in a tmux session of its own, and
# every permission rule in settings.json stays in force.
#
#   claude_overnight 'Add a --json flag to tk, with tests'
#   claude_overnight              # fill in overnight-task.md in $EDITOR
#   claude_overnight "$(<task.md)"
#   claude_overnight --max-budget-usd 5 'Fix the typo in README.md'
#
# claude -p stops the run when its cost gets to the budget: 20 US dollars, or
# the amount of --max-budget-usd. Without a cap, a run that loops spends money
# all night and nobody sees it.
#
# An interactive session stops at the first `ask` rule (git push, chmod, a
# retry outside the sandbox) and waits there until you are back. With
# --permission-prompts none, Claude Code denies that call instead, tells
# Claude that nobody can approve it, and the run continues. The appended
# system prompt tells Claude to list those calls in its final report, so that
# you can do them yourself in the morning.
#
# It refuses to start on main, master or origin's default branch, or with
# changed or untracked files, so that the morning review is the commits after
# the start and nothing else. It also refuses a repository that Claude Code
# does not trust yet (see below). caffeinate keeps the Mac out of idle sleep
# for the length of the run. A closed lid still puts a laptop to sleep.
#
# While the run works, the top pane of its window shows the progress (see
# claude_overnight_watch). Each run keeps its task, system prompt, session id,
# JSON result, report, stderr and check logs in
# $XDG_STATE_HOME/claude-overnight/<run>/. When the run ends, the window shows
# the report, the cost and the denied calls. Then it runs the commands of the
# "Done when" section of the task, shows pass or fail for each (see
# _claude_overnight_checks), and shows the new commits. A desktop
# notification goes out, and `claude --resume <session id>` continues the
# same conversation.
function claude_overnight() {
  emulate -L zsh

  local REPLY
  local -a reply
  _claude_overnight_options "$@" || return
  local budget=$REPLY
  set -- "${reply[@]}"

  local cmd
  for cmd in claude tmux jq uuidgen; do
    if ((!$+commands[$cmd])); then
      print -ru2 -- "claude_overnight: $cmd not found"
      return 127
    fi
  done

  local root branch default_branch base
  if ! root=$(git rev-parse --show-toplevel 2>/dev/null); then
    print -ru2 -- 'claude_overnight: not inside a git repository'
    return 1
  fi
  if ! branch=$(git -C "$root" symbolic-ref --quiet --short HEAD); then
    print -ru2 -- 'claude_overnight: HEAD is detached; check out a work branch'
    return 1
  fi
  default_branch=$(git -C "$root" symbolic-ref --quiet --short \
    refs/remotes/origin/HEAD 2>/dev/null)
  if [[ $branch == (main|master|${default_branch#origin/}) ]]; then
    print -ru2 -- "claude_overnight: refusing to run on $branch;" \
      'check out a work branch first'
    return 1
  fi
  if [[ -n $(git -C "$root" status --porcelain) ]]; then
    print -ru2 -- "claude_overnight: $root has changed or untracked files;" \
      'commit or stash them first'
    return 1
  fi
  base=$(git -C "$root" rev-parse HEAD) || return

  # claude -p skips the trust dialog, so it would load the settings and hooks
  # of a repository that you never looked at. Also, as of Claude Code
  # 2.1.353, git in a -p run in a folder that is not trusted cannot get to the
  # GPG key, so every signed commit fails. Trust is recorded when you accept
  # the dialog in an interactive session in that folder.
  local claude_json=${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json
  if ! jq -e --arg root "$root" \
    '.projects[$root].hasTrustDialogAccepted == true' "$claude_json" \
    >/dev/null 2>&1; then
    print -ru2 -- "claude_overnight: Claude Code does not trust $root yet;" \
      'run claude there once and accept the trust dialog'
    return 1
  fi

  # claude -p skips a settings file that fails validation and prints no
  # error, so one broken settings.json would drop the sandbox and the deny
  # rules for the whole night. jq finds a file that is not valid JSON. It does
  # not find valid JSON with a wrong value in it.
  local file
  for file in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" \
    "$root"/.claude/settings{,.local}.json; do
    [[ -e $file ]] || continue
    if ! jq empty "$file" 2>/dev/null; then
      print -ru2 -- "claude_overnight: $file is not valid JSON"
      return 1
    fi
  done

  local stamp run_dir session_id
  stamp=$(date +%Y%m%d-%H%M%S)
  run_dir=${XDG_STATE_HOME:-$HOME/.local/state}/claude-overnight
  mkdir -p -- "$run_dir" || return
  # No -p here: mkdir fails if a run started in the same second, so that this
  # run cannot write over the files of the other one.
  run_dir+=/$stamp-${root:t}
  mkdir -- "$run_dir" || return

  # With no task on the command line, the editor opens a copy of the template.
  # Its HTML comments are notes for you, so they are removed before Claude
  # reads the task. A task that is still the bare template counts as empty,
  # so that quitting the editor without changes cancels the run.
  local task_file=$run_dir/task.md
  local template=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/overnight-task.md
  local task='' blank=''
  if (($# > 0)); then
    task=$*
  else
    if [[ -r $template ]]; then
      cp -- "$template" "$task_file" || return
      blank=$(<"$template")
      blank=${(S)blank//'<!--'*'-->'/}
    fi
    ${=VISUAL:-${EDITOR:-nvim}} -- "$task_file"
    [[ -f $task_file ]] && task=$(<"$task_file")
  fi
  task=${(S)task//'<!--'*'-->'/}
  if [[ $task != *[^[:space:]]* || $task == "$blank" ]]; then
    print -ru2 -- 'claude_overnight: the task is empty; nothing started'
    rm -f -- "$task_file"
    rmdir -- "$run_dir"
    return 1
  fi
  print -r -- "$task" >"$task_file"

  session_id=$(uuidgen) || return
  session_id=${(L)session_id}
  print -r -- "$session_id" >"$run_dir/session-id"

  # Written in ASD-STE100 style, because Claude follows it with no person to
  # ask what a rule means. ste-lint.py from the asd-ste100 skill checks it.
  cat >"$run_dir/system-prompt.md" <<'EOF'
You work on this task alone. Nobody reads your messages or answers a
permission prompt until the morning. Obey these rules.

1. Work only on the current git branch. Do not change to a different branch.
2. Do not push. Do not open a pull request.
3. Commit each step when it is complete. Use a conventional commit message.
4. Stage each file by its path. The permission rules block "git add -A",
   "git add ." and "git commit -a".
5. Run each git command alone in its own Bash call, without "&&", "cd" or
   "git -C". The sandbox settings run a git command that is alone outside the
   sandbox, so that the commit can use the GPG key. Do not set
   dangerouslyDisableSandbox. That setting always needs a person to approve
   it.
6. Do not ask questions. When the task leaves a choice open, use the option
   that is easiest to undo. Record the choice for the final report.
7. When a permission rule or the auto mode check denies a tool call, nobody
   can approve it. Do not try the call again. Do not find a different way to
   do the same action. Record the call for the final report. Then continue
   with the work that does not need it.
8. When a step fails three times, stop work on that step. Record the step and
   the last error for the final report. Then continue with the next step.
9. Do not use a mock or a stub to make a failing check pass.
10. Before you finish, run the tests, type checks and linters of the project
    that apply to the changed files.
11. Finish with a report that has these sections:
    - Done: each completed step, with its commit.
    - Not done: each incomplete step, with the reason.
    - Needs a person: each denied call, with the exact command or tool call
      and the reason that you needed it.
    - Decisions: each choice that you made without the user.
    - Check: the commands that test the changes.
EOF

  # tmux starts the command in a new shell, which does not have these
  # functions. zsh -c reads .zshenv, which sets PATH and CLAUDE_CONFIG_DIR,
  # and then sources this file again (it only defines functions).
  local -a run=(zsh -c 'source -- "$1" && shift && _claude_overnight_run "$@"'
    zsh "${functions_source[claude_overnight]}" "$run_dir" "$session_id"
    "$base" "$branch" "$budget")

  # The run gets a tmux session of its own, not a window in the current one.
  # Started from an agent-hatch popup (prefix + y), a window would join that
  # agent's session: it would die with that session, and keys that you type
  # to leave the popup would reach the run. The @hatch_dedicated mark is the
  # one that agent-hatch puts on its own sessions. Without it, Enter in the
  # prefix + u picker moves your whole client to the session. With it, the
  # picker opens the run in a popup, which M-d closes. detach-on-destroy on
  # closes that popup when the session ends.
  local target=overnight-$stamp
  tmux new-session -d -s "$target" -c "$root" -- "${run[@]}" || return
  tmux set-option -t "=$target:" @hatch_dedicated claude
  tmux set-option -t "=$target:" detach-on-destroy on

  # claude -p prints nothing until it ends, so the progress shows in a pane
  # above the run, from claude_overnight_watch. The progress pane gets the
  # focus, so that the keys you type reach it and not the run. Ctrl-C there
  # closes only that pane. The run closes the progress pane when it ends, and
  # the report then fills the window.
  local watch_pane
  watch_pane=$(tmux split-window -b -l 80% -P -F '#{pane_id}' \
    -t "=$target:" -- zsh -c \
    'source -- "$1" && shift && claude_overnight_watch "$@"' \
    zsh "${functions_source[claude_overnight]}" "$session_id") &&
    tmux set-option -p -t "$watch_pane" @overnight_watch 1

  print -r -- "claude_overnight: started in tmux session $target, on $branch," \
    "with a budget of $budget USD"
  print -r -- "Run files: $run_dir"
  print -r -- 'Watch: prefix + u, then Enter on its row. M-d closes the view.'
}

# The options of claude_overnight. Sets REPLY to the budget in US dollars and
# reply to the words of the task. Returns 64 for an option that is not valid.
#
# A word that starts with -- and is not an option is refused, not read as the
# start of the task, so that a typo such as --max-budget 5 cannot start a run
# with the default budget. -- ends the options, for a task that starts with --.
function _claude_overnight_options() {
  emulate -L zsh
  REPLY=20
  while (($# > 0)); do
    case $1 in
      --max-budget-usd)
        if (($# < 2)); then
          print -ru2 -- 'claude_overnight: --max-budget-usd needs an amount'
          return 64
        fi
        if [[ ! $2 =~ '^[0-9]+([.][0-9]+)?$' || $2 != *[1-9]* ]]; then
          print -ru2 -- "claude_overnight: --max-budget-usd: '$2' is not" \
            'a positive amount in US dollars'
          return 64
        fi
        REPLY=$2
        shift 2
        ;;
      --)
        shift
        break
        ;;
      --*)
        print -ru2 -- "claude_overnight: unknown option ${1%%[[:space:]]*}"
        return 64
        ;;
      *) break ;;
    esac
  done
  reply=("$@")
}

# The part of claude_overnight that runs in the tmux window. It ends in an
# interactive shell in the repository, so that the report stays on screen.
function _claude_overnight_run() {
  emulate -L zsh
  local run_dir=$1 session_id=$2 base=$3 branch=$4 budget=$5

  print -r -- "claude_overnight: Claude works on $branch." \
    'The report shows here when the run ends.'
  print -r -- "Session $session_id, started $(date '+%F %T')," \
    "budget $budget USD."
  print -r -- 'M-d closes this view, and the run continues. Ctrl-C does' \
    'nothing here. To stop the run: prefix + u, then ctrl-x on its row.'

  # A Ctrl-C that is meant for the progress pane can land here, and SIGINT
  # stops claude and this shell before the report shows. stty -isig makes the
  # terminal send no signal for Ctrl-C, Ctrl-\ or Ctrl-Z while claude and the
  # checks run. claude stays in the foreground process group of the terminal.
  # A tool that claude starts can open the terminal, and in a background group
  # it would stop.
  #
  # ctrl-x in the picker sends TERM to this shell only, and the trap passes
  # it on to claude. wait, not a foreground command, lets the trap run while
  # claude works (see _claude_overnight_wait). When you kill the session, tmux
  # sends HUP to this shell, and the trap passes that on too. After a stop,
  # the checks of the "Done when" section do not run.
  local tty_state
  tty_state=$(stty -g 2>/dev/null) && stty -isig
  claude -p \
    --output-format json \
    --max-budget-usd "$budget" \
    --permission-mode auto \
    --permission-prompts none \
    --session-id "$session_id" \
    --name "overnight $branch" \
    --append-system-prompt "$(<"$run_dir/system-prompt.md")" \
    <"$run_dir/task.md" >"$run_dir/result.json" 2>"$run_dir/stderr.log" &
  local job=$!
  local -i stopped=0 rc
  trap 'stopped=1; kill -TERM "$job" 2>/dev/null' HUP TERM
  _claude_overnight_wait "$job"
  rc=$?
  trap 'stopped=1' HUP TERM

  local pane
  for pane in ${(f)"$(tmux list-panes -t "${TMUX_PANE:-}" \
    -F '#{pane_id} #{@overnight_watch}' 2>/dev/null)"}; do
    [[ $pane == *' 1' ]] && tmux kill-pane -t "${pane%% *}"
  done

  # The output of claude -p was not checked for a run that the budget stops,
  # or for a run that fails before its first turn (Claude Code 2.1.353).
  # Output that is not a JSON object goes to report.md as it is, so that no
  # text is lost.
  local json=$run_dir/result.json report=$run_dir/report.md failure=''
  local -i is_json=0
  if jq -e 'type == "object"' "$json" >/dev/null 2>&1; then
    is_json=1
    jq -r '.result | strings' "$json" >"$report"
    failure=$(jq -r 'select(.is_error == true) | .subtype // "error"' "$json")
  else
    cp -- "$json" "$report"
  fi

  print
  if [[ -s $report ]]; then
    cat -- "$report"
  elif ((is_json)); then
    print -r -- 'The JSON result has no result text. See result.json.'
  fi
  if [[ -s $run_dir/stderr.log ]]; then
    print -r -- $'\n--- stderr'
    cat -- "$run_dir/stderr.log"
  fi
  print -r -- $'\n--- run summary'
  if ((is_json)); then
    _claude_overnight_summary "$json" "$budget"
  else
    print -r -- 'claude printed no JSON result. report.md holds its output.'
  fi

  local -a reply
  _claude_overnight_checks "$run_dir" "$stopped"
  local -i passed=$reply[1] checks=$reply[2]
  trap - HUP TERM

  # The keys typed here during the run wait in the terminal, and the shell at
  # the end would read them as a command line. With min 0 time 0, read
  # returns at once when no key waits, so cat ends.
  if [[ -n $tty_state ]]; then
    stty -icanon min 0 time 0 && cat >/dev/null
    stty "$tty_state"
  fi

  print -r -- $'\n--- commits since the start'
  git --no-pager log --oneline "$base..HEAD"
  print -r -- $'\n--- continue the conversation'
  print -r -- "claude --resume $session_id"

  local commits message tmux_session ending=''
  commits=$(git rev-list --count "$base..HEAD")
  tmux_session=$(tmux display-message -p -t "${TMUX_PANE:-}" '#S' 2>/dev/null)
  if ((rc == 0)) && [[ -z $failure ]]; then
    message="Finished with $commits new commits."
    ending=" The report is in tmux session $tmux_session (M-s)."
  else
    message="Stopped with exit code $rc${failure:+ ($failure)} after"
    message+=" $commits new commits."
  fi
  if ((checks > 0)); then
    message+=" $passed of $checks checks passed."
  fi
  message+=$ending
  source -- "${ZDOTDIR:-$HOME/.config/zsh}/src/notify.zsh"
  notify "$message" 'Claude overnight' "${PWD:t} ($branch)" Glass

  exec zsh -i
}

# Print the result, cost, turns, time, models and denied calls from the JSON
# result of claude -p.
#
# Arguments:
#   The path of the JSON result.
#   The budget in US dollars.
#
# Only a few of these fields were seen in real output, and the fields of a
# permission_denials entry were never seen. A field that is missing or of an
# unexpected type shows as "unknown", so that the report still shows.
function _claude_overnight_summary() {
  emulate -L zsh
  jq -r --arg budget "$2" '
    def pad2: tostring | if length < 2 then "0" + . else . end;
    def dollars: (. * 100 | round) as $c
      | "$\($c / 100 | floor).\($c % 100 | pad2)";
    def clock: (. / 1000 | floor) as $s
      | "\($s / 3600 | floor):\($s % 3600 / 60 | floor | pad2):\($s % 60
        | pad2)";
    def one_line: tostring | gsub("\\s+"; " ") | .[0:300];
    def call:
      if type != "object" then one_line
      else (.tool_name // "unknown tool" | tostring) as $tool
        | (.tool_input
          | if type == "object" then
              .command // .file_path // .notebook_path // .url // .pattern
                // .query // (if length > 0 then tojson else null end)
            else . end) as $input
        | if $input == null then $tool
          else "\($tool): \($input | one_line)" end
      end;
    "Result: \(.subtype // "unknown")"
      + (if .is_error == true then " (an error)" else "" end),
    "Cost: \(.total_cost_usd
      | if type == "number" then dollars else "unknown" end)"
      + " of the $\($budget) budget",
    "Turns: \(.num_turns // "unknown")",
    "Time: \(.duration_ms
      | if type == "number" then clock else "unknown" end)",
    "Models: \(.modelUsage
      | if type == "object" and length > 0 then keys | join(", ")
        else "unknown" end)",
    (.permission_denials | if type == "array" then . else [] end
      | "Denied calls: \(length)", (.[] | "  " + call))' "$1"
}

# Wait until the background job with the pid $1 ends, and keep the Mac out of
# idle sleep until then. Returns the exit status of the job.
#
# A trapped signal ends wait early, so wait again until the job is gone. The
# trap of the caller sends TERM to this pid, so that the pid must be the
# command itself, and not a subshell that does not pass TERM on.
function _claude_overnight_wait() {
  emulate -L zsh
  local -i rc
  if (($+commands[caffeinate])); then
    caffeinate -i -w "$1" &!
  fi
  while :; do
    wait "$1"
    rc=$?
    kill -0 "$1" 2>/dev/null || return rc
  done
}

# Run each command of the "Done when" section of the task, and show pass or
# fail for each. Sets reply to the number of commands that passed and the
# number of commands.
#
# Arguments:
#   The run folder. The commands come from task.md in this folder, which the
#   sandbox does not let Claude change. Claude can change a task file in the
#   repository, and with it the checks.
#   1 if the run was stopped, so that no command runs. Otherwise 0.
#
# Each command runs from the repository root in a new zsh process, with its
# output in checks/<n>.log. The time limit of 30 minutes (1800 seconds) stops
# a command that hangs, so that the notification still goes out. ctrl-x in
# the picker, or the end of the tmux session, stops the command that runs and
# the commands after it do not run.
function _claude_overnight_checks() {
  emulate -L zsh
  local run_dir=$1
  local -i stopped=$2 passed=0 total=0
  reply=(0 0)

  local -a items
  items=(${(f)"$(_claude_overnight_done_when "$run_dir/task.md")"})
  ((${#items} > 0)) || return 0

  local -a limit=()
  local note=''
  if (($+commands[timeout])); then
    limit=(timeout 1800)
  elif (($+commands[gtimeout])); then
    limit=(gtimeout 1800)
  else
    note=' (no time limit: timeout not found)'
  fi
  print -r -- $'\n--- checks of "Done when"'"$note"
  mkdir -p -- "$run_dir/checks" || return

  local item cmd why job=''
  local -i check_rc
  trap 'stopped=1; kill -TERM "$job" 2>/dev/null' HUP TERM
  for item in "${items[@]}"; do
    cmd=${item#*$'\t'}
    if [[ $item != run$'\t'* ]]; then
      printf '%-12s %s\n' 'not checked' "$cmd"
      continue
    fi
    total+=1
    if ((stopped)); then
      printf '%-12s %s\n' 'not run' "$cmd"
      continue
    fi
    "${limit[@]}" zsh -c "$cmd" </dev/null >"$run_dir/checks/$total.log" 2>&1 &
    job=$!
    _claude_overnight_wait "$job"
    check_rc=$?
    if ((check_rc == 0)); then
      passed+=1
      printf '%-12s %s\n' pass "$cmd"
      continue
    fi
    if ((stopped)); then
      why='stopped'
    elif ((check_rc == 124 && ${#limit} > 0)); then
      why='time limit'
    else
      why="exit code $check_rc"
    fi
    printf '%-12s %s  (%s, checks/%d.log)\n' fail "$cmd" "$why" "$total"
  done
  reply=("$passed" "$total")
}

# Print the boxes of the "Done when" section of the task file $1, one line
# for each: "run", a tab and the command for a command line, or "skip", a tab
# and the text after the box for any other box.
#
# The section starts at the line "## Done when" and ends at the next line
# that starts with "## ". A command line starts at the left margin, with a
# box, one command in backticks and the word "passes":
#
#   - [ ] `zsh -n a.zsh` passes.
#
# The form is strict, so that a line such as - [ ] `report.md` holds the text
# does not run report.md.
function _claude_overnight_done_when() {
  emulate -L zsh
  local line
  local -i in_section=0
  while IFS= read -r line || [[ -n $line ]]; do
    if ((!in_section)); then
      [[ $line =~ '^## Done when[[:space:]]*$' ]] && in_section=1
      continue
    fi
    [[ $line == '## '* ]] && break
    if [[ $line =~ '^- \[[ xX]\] `([^`]+)` passes\.?[[:space:]]*$' ]]; then
      print -r -- "run"$'\t'"$match[1]"
    elif [[ $line =~ '^[[:space:]]*- \[[ xX]\] ' ]]; then
      print -r -- "skip"$'\t'"${line#*\] }"
    fi
  done <"$1"
}

# Follow an overnight run, one line for each step: the notes that Claude
# writes, each tool call, and each call that a permission rule denied. It
# reads the transcript that Claude Code writes under
# $CLAUDE_CONFIG_DIR/projects/ while it works, from the start of the run.
# Ctrl-C quits, and the run continues.
#
#   claude_overnight_watch                # the newest run
#   claude_overnight_watch <session id>
function claude_overnight_watch() {
  emulate -L zsh

  local session_id=$1
  if [[ -z $session_id ]]; then
    local state=${XDG_STATE_HOME:-$HOME/.local/state}/claude-overnight
    local -a runs
    runs=("$state"/*/session-id(N.On))
    if ((!$#runs)); then
      print -ru2 -- 'claude_overnight_watch: no run found'
      return 1
    fi
    session_id=$(<"$runs[1]")
  fi

  print -r -- "claude_overnight_watch: $session_id." \
    'Ctrl-C closes this view, and the run continues.'

  local config=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
  local -a files
  until files=("$config"/projects/*/"$session_id".jsonl(N)); (($#files)); do
    sleep 2
  done

  # One output line for each note, tool call or denial. fromjson? skips a line
  # that Claude Code has not finished writing. A denial names only the id of
  # its tool call, so .calls keeps the label of each call by id.
  local program='
    def clock: (.timestamp // "")[0:19]
      | if . == "" then "     "
        else . + "Z" | fromdateiso8601 | strflocaltime("%H:%M") end;
    def line(n): tostring | gsub("\\s+"; " ") | .[0:n];
    def grey: "\u001b[90m" + . + "\u001b[0m";
    foreach (inputs | fromjson?) as $e ({calls: {}};
      .out = []
      | ($e | clock | grey) as $t
      | if $e.type == "assistant" then
          reduce ($e.message.content[]? | objects) as $c (.;
            if $c.type == "text" then
              .out += ["\($t) \($c.text | line(400))"]
            elif $c.type == "tool_use" then
              ($c.input.description // $c.input.command
                // $c.input.file_path // $c.input.pattern // $c.name
                | line(160)) as $l
              | .calls[$c.id] = $l
              | .out += ["\($t) \u001b[36m▸\u001b[0m \($l)"]
            else . end)
        elif $e.type == "user" then
          reduce ($e.message.content[]? | objects
            | select(.type == "tool_result")) as $r (.;
            if ($r.content
              | if type == "array" then map(.text? // "") | join(" ")
                else tostring end
              | test("Permission for this tool use was denied"))
            then .out += ["\($t) \u001b[31m✗ denied:\u001b[0m "
              + (.calls[$r.tool_use_id] // "a tool call")]
            else . end)
        else . end;
      .out[])'

  tail -n +1 -F -- "$files[1]" | jq -nrR --unbuffered "$program"
}

# Start one or more claude_factory plans that run while you are away, in a
# tmux session of their own. It works in the same way as claude_overnight,
# whose comments give the reason for each part that the two share.
#
#   claude_factory_run my-plan
#   claude_factory_run my-plan --run-usd 60 --stop-at 06:30
#   claude_factory_run my-plan other-plan last-plan
#
# One plan starts `claude_factory run`. More than one start
# `claude_factory queue`, which runs them one after the other.
#
# Arguments:
#   The plans. Each one is a path to a plan.md or to its folder, or the name of
#   a plan of the current repository.
#   Flags for `claude_factory run` or `claude_factory queue`, from the first
#   word that starts with -. They get there unchanged.
#
# `claude_factory status` first reads each plan, in the foreground. If it
# cannot read one, such as after a typo in the name, nothing starts. `validate`
# would also look at the files of the branch that is checked out, and a plan can
# start from another branch. The driver itself checks each plan on the right
# branch, and also the trust and the working tree. So a run that it refuses
# shows the reason in the window and in the notification.
#
# With one plan, the top pane of the window shows `claude_factory status
# --follow`. A queue has no such pane, because it prints the progress of each
# plan itself. When the run ends, the window shows the report of the driver and
# the new commits, and a desktop notification gives the result.
#
# The prefix + u picker lists a pane only while an agent has a record on it, so
# the run has no row while the driver runs checks between two agents.
function claude_factory_run() {
  emulate -L zsh

  local label=$1 plan
  local -a plans
  while (($# > 0)) && [[ $1 != -* ]]; do
    plan=$1
    shift
    # The run starts in the repository root, so a path that is relative to the
    # current folder must become absolute. This is the test that claude_factory
    # uses to tell a path from a plan name. It expands a leading ~ itself.
    if [[ $plan != '~'* && ($plan == */* || $plan == *.md || -e $plan) ]]; then
      plan=${plan:a}
    fi
    plans+=("$plan")
  done
  if ((${#plans} == 0)); then
    print -ru2 -- 'usage: claude_factory_run <plan>... [claude_factory flags]'
    return 64
  fi

  if ((!$+commands[tmux])); then
    print -ru2 -- 'claude_factory_run: tmux not found'
    return 127
  fi
  if ((!$+functions[pycli_cmdline])); then
    print -ru2 -- 'claude_factory_run: pycli_cmdline not found (pycli.zsh)'
    return 127
  fi

  local root
  if ! root=$(git rev-parse --show-toplevel 2>/dev/null); then
    print -ru2 -- 'claude_factory_run: not inside a git repository'
    return 1
  fi

  # From the root, as the run, so that both find the same plan.
  local status_cmd
  local -i unreadable=0
  for plan in "${plans[@]}"; do
    status_cmd=$(pycli_cmdline claude_factory status "$plan") || return
    (cd -- "$root" && eval "$status_cmd >/dev/null") || unreadable+=1
  done
  if ((unreadable > 0)); then
    print -ru2 -- 'claude_factory_run: nothing started'
    return 1
  fi

  local target
  target=factory-$(date +%Y%m%d-%H%M%S)
  local subcommand=run
  if ((${#plans} > 1)); then
    subcommand=queue
    label="${#plans} plans"
  fi

  # A new shell in tmux does not have the claude_factory function, so each
  # command goes there as a line of shell.
  local run_cmd
  run_cmd=$(pycli_cmdline claude_factory "$subcommand" "${plans[@]}" \
    "$@") || return

  local lib=${functions_source[claude_factory_run]}
  tmux new-session -d -s "$target" -c "$root" -- \
    zsh -c 'source -- "$1" && shift && _claude_factory_run "$@"' \
    zsh "$lib" "$label" "$run_cmd" || return
  tmux set-option -t "=$target:" @hatch_dedicated claude
  tmux set-option -t "=$target:" detach-on-destroy on

  if ((${#plans} == 1)); then
    # The progress pane has the focus, so that a Ctrl-C there does not reach
    # the run. The run closes the pane by its @overnight_watch mark.
    status_cmd=$(pycli_cmdline claude_factory status "${plans[1]}" --follow)
    local watch_pane
    watch_pane=$(tmux split-window -b -l 80% -P -F '#{pane_id}' \
      -t "=$target:" -c "$root" -- zsh -c 'print -r -- "$1"; eval "$2"' \
      zsh 'Ctrl-C closes this view, and the run continues.' "$status_cmd") &&
      tmux set-option -p -t "$watch_pane" @overnight_watch 1
  fi

  print -r -- "claude_factory_run: started $label in tmux session $target"
  print -r -- 'Watch: prefix + u, then Enter on its row. M-d closes the view.' \
    'The row shows only while an agent works.'
  # No = before the names: zsh reads a word such as =name as the path of a
  # command. tmux does not attach from inside tmux, where M-s works.
  print -r -- "At any time: M-s, or outside tmux: tmux attach -t $target"
  print -r -- "To stop the run: tmux kill-session -t $target"
}

# The part of claude_factory_run that runs in the tmux window, from the
# repository root. It ends in an interactive shell there.
#
# Arguments:
#   The plan, as the user typed it, or the number of plans, for the texts.
#   The command line of the driver, from pycli_cmdline.
function _claude_factory_run() {
  emulate -L zsh
  local label=$1 run_cmd=$2

  # The branch of a plan can hold commits of an earlier run. So a commit is new
  # when no local branch had it at the start. A queue also goes back to the
  # branch from before, so that HEAD has none of its commits.
  local -a known
  known=(${(f)"$(git rev-parse HEAD --branches 2>/dev/null)"})

  print -r -- "claude_factory_run: $label, started $(date '+%F %T')."
  print -r -- 'M-d closes this view, and the run continues. Ctrl-C does' \
    'nothing here. To stop the run: prefix + u, then ctrl-x on its row, which' \
    'shows only while an agent works. tmux kill-session stops it at any time.'

  # See _claude_overnight_run for stty and the trap. The & goes inside the
  # eval, so that $! is the driver and not a subshell, which would not pass
  # TERM on.
  local tty_state
  tty_state=$(stty -g 2>/dev/null) && stty -isig
  eval "$run_cmd </dev/null &"
  local job=$!
  local -i rc
  trap 'kill -TERM "$job" 2>/dev/null' HUP TERM
  _claude_overnight_wait "$job"
  rc=$?
  # A second signal must not stop this shell before the notification.
  trap '' HUP TERM

  local pane
  for pane in ${(f)"$(tmux list-panes -t "${TMUX_PANE:-}" \
    -F '#{pane_id} #{@overnight_watch}' 2>/dev/null)"}; do
    [[ $pane == *' 1' ]] && tmux kill-pane -t "${pane%% *}"
  done

  # Drop the keys typed here during the run, or the shell at the end reads
  # them as a command line.
  if [[ -n $tty_state ]]; then
    stty -icanon min 0 time 0 && cat >/dev/null
    stty "$tty_state"
  fi

  print -r -- $'\n--- commits since the start'
  git --no-pager log --oneline --branches --not "${known[@]}"

  local commits tmux_session
  commits=$(git rev-list --count --branches --not "${known[@]}")
  tmux_session=$(tmux display-message -p -t "${TMUX_PANE:-}" '#S' 2>/dev/null)
  source -- "${ZDOTDIR:-$HOME/.config/zsh}/src/notify.zsh"
  notify "$(_claude_factory_run_message "$rc" "${commits:-0}" "$tmux_session")" \
    'Claude factory' "${PWD:t} ($label)" Glass

  trap - HUP TERM
  exec zsh -i
}

# Print the text of the notification.
#
# Arguments:
#   The exit code of `claude_factory run`.
#   The number of new commits.
#   The name of the tmux session, or nothing after a kill-session, which
#   leaves no window to point to.
function _claude_factory_run_message() {
  emulate -L zsh
  local -i rc=$1
  local commits=$2 tmux_session=$3
  local message shown='The report is'
  case $rc in
    0) message="Completed with $commits new commits." ;;
    1)
      message='The run did not start.'
      shown='The reason is'
      ;;
    3) message="Halted after $commits new commits." ;;
    4) message="Stopped after $commits new commits." ;;
    *) message="Ended with exit code $rc after $commits new commits." ;;
  esac
  if [[ -n $tmux_session ]]; then
    message+=" $shown in tmux session $tmux_session (M-s)."
  fi
  print -r -- "$message"
}

# Browse Claude Code's auto-memory across every project: pick with fzf, read in
# the preview, open the picks in $EDITOR.
#
#   claude_memory                 # every memory, newest first
#   claude_memory dotfiles        # start with the query "dotfiles"
#   claude_memory | xargs rm      # stdout not a tty: print paths instead
function claude_memory() {
  emulate -L zsh
  zmodload -F zsh/stat b:zstat

  local root="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"

  # `om` sorts the whole expansion by mtime, so the newest memory comes first
  # whichever project it lives in. MEMORY.md is only the index of the others.
  local -a files
  files=("$root"/*/memory/**/*.md(N.om))
  files=(${files:#*/MEMORY.md})

  (( $#files )) || { print -r -- "No Claude memories under $root"; return 0; }

  # One awk over every file, reading only the frontmatter. `type` may sit at
  # the top level or indented under `metadata:`, depending on which version of
  # Claude Code wrote the file. Empty fields become "-": read collapses runs of
  # tabs, so an empty column would shift every column after it.
  local fields
  fields=$(awk -v sq="'" '
    function value(s) {
      sub(/^[^:]*:[[:space:]]*/, "", s)
      sub(/[[:space:]]+$/, "", s)
      if (s ~ /^".*"$/) { s = substr(s, 2, length(s) - 2); gsub(/\\"/, "\"", s) }
      else if (s ~ "^" sq ".*" sq "$") { s = substr(s, 2, length(s) - 2); gsub(sq sq, sq, s) }
      gsub(/\t/, " ", s)
      return s
    }
    function flush() {
      if (file == "") return
      if (name == "") { name = file; sub(/.*\//, "", name); sub(/\.md$/, "", name) }
      print file "\t" name "\t" (type == "" ? "-" : type) "\t" desc
      file = ""
    }
    FNR == 1 {
      flush()
      file = FILENAME; name = type = desc = ""
      in_fm = ($0 ~ /^---[[:space:]]*$/)
      next
    }
    !in_fm { next }
    /^---[[:space:]]*$/ { in_fm = 0; next }
    /^name:/ { name = value($0); next }
    /^description:/ { desc = value($0); next }
    /^[[:space:]]*type:/ { type = value($0); next }
    END { flush() }
  ' "${files[@]}") || return 1

  # Project dirs are the cwd with every non-alphanumeric turned into "-", so
  # the home prefix is recognisable but the rest can't be turned back into a
  # path.
  local home_key=${HOME//[^A-Za-z0-9]/-}

  local -a f_file f_date f_proj f_type f_name f_desc mtime
  local file name type desc proj
  integer proj_w=0
  while IFS=$'\t' read -r file name type desc; do
    [[ -n $file ]] || continue
    proj=${${file#$root/}%%/*}
    proj=${${proj#$home_key}#-}
    proj=${proj:-'~'}
    zstat -F '%Y-%m-%d' -A mtime +mtime -- "$file"
    f_file+=("$file")
    f_date+=("${mtime[1]}")
    f_proj+=("$proj")
    f_type+=("$type")
    f_name+=("$name")
    f_desc+=("$desc")
    (( $#proj > proj_w )) && proj_w=$#proj
  done <<< "$fields"

  local -A type_color=(user 34 feedback 33 project 32 reference 35)

  local -a rows
  local i t
  for i in {1..$#f_file}; do
    t=${f_type[$i]}
    rows+=("${f_file[$i]}"$'\t'"$(printf '\e[90m%s\e[0m  \e[36m%s\e[0m  \e[%sm%-9s\e[0m  \e[1m%s\e[0m  \e[90m%s\e[0m' \
      "${f_date[$i]}" "${(r:$proj_w:)f_proj[$i]}" "${type_color[$t]:-0}" "$t" "${f_name[$i]}" "${f_desc[$i]}")")
  done

  # {1} is the path, hidden from the list by --with-nth, so typing only matches
  # the date, project, type, name and description.
  local preview='cat -- {1}'
  (( $+commands[bat] )) && preview='bat --color=always --style=numbers --language=markdown -- {1}'

  local -a selection
  selection=("${(@f)$(print -rl -- "${rows[@]}" \
    | fzf --ansi \
      --multi \
      --height=80% \
      --delimiter='\t' \
      --with-nth=2.. \
      --accept-nth=1 \
      --prompt='Memory> ' \
      --query="$*" \
      --header='enter: open in editor · tab: multi-select · ctrl-/: toggle preview' \
      --preview="$preview" \
      --preview-window='right,60%,wrap,<120(down,60%,wrap)')}") || return 0
  [[ -n ${selection[1]} ]] || return 0

  [[ -t 1 ]] || { print -rl -- "${selection[@]}"; return 0; }

  ${=VISUAL:-${EDITOR:-nvim}} -- "${selection[@]}"
}

# Export the Bash commands that one Claude Code session ran, as a JSON array
# of {timestamp, session_id, command} in time order.
#
#   claude_cmds                                  # pick the session in fzf
#   claude_cmds 6dce8017                         # a unique id prefix is enough
#   claude_cmds latest                           # the most recently active one
#   claude_cmds 6dce8017 | jq -r '.[].command'
#
# The commands come from atuin's thread capture, not from its shell history.
# `atuin hook claude-code` gives each history row it writes a new atuin
# session id, so history.db has no column that links a command to the Claude
# Code session that ran it. A thread is stored under Claude Code's own
# session id.
#
# Each subagent has its own thread with an `agent-...` id. The export includes
# the commands of every subagent that the session started, with the
# subagent's id in session_id. A timestamp is the time at which the tool call
# went into the transcript, in UTC. That is before the command ran, and before
# any permission prompt for it.
function claude_cmds() {
  emulate -L zsh
  setopt pipefail

  if (($# == 0)); then
    local picked
    picked=$(_claude_cmds_pick) || return
    set -- "$picked"
  fi

  if (($# != 1)); then
    print -ru2 -- 'usage: claude_cmds [session-id | unique prefix | latest]'
    return 64
  fi

  # atuin prints a tool call's input as a JSON-encoded string, not an object.
  local extract='select(.kind == "message") | .timestamp as $ts | .content[]?
    | select(.type == "tool_call" and .name == "Bash")
    | {timestamp: $ts, session_id: $sid,
       command: (.input | if type == "string" then fromjson else . end).command}'

  local thread sid
  thread=$(atuin threads show --style ndjson "$1") || return
  sid=$(jq -r 'select(.kind == "session") | .session_id' <<<"$thread") || return

  local -a subagents
  subagents=(${(f)"$(atuin threads list --style ndjson | jq -r --arg sid "$sid" \
    'select(.parent_kind == "subagent" and .parent.session_id == $sid) | .session_id')"})

  # sort_by compares the timestamps as strings. That gives time order only
  # because atuin prints every timestamp with the same +00:00 offset.
  {
    jq -c --arg sid "$sid" "$extract" <<<"$thread"
    local id
    for id in $subagents; do
      atuin threads show --style ndjson "$id" | jq -c --arg sid "$id" "$extract"
    done
  } | jq -s 'sort_by(.timestamp)'
}

# The fzf picker for a bare `claude_cmds`. It prints the session id of the
# pick. A row shows when the session was last active, its directory, its title
# and its first prompt. Subagents get no row, because claude_cmds exports their
# commands with the parent session. The preview shows the commands that
# claude_cmds exports for the session under the cursor.
#
# fzf matches the query against the rows. ctrl-r switches to atuin's full-text
# search, which also looks at every message and tool call, so a word from a
# command finds the session that ran it. That search matches whole words only,
# so a word finds nothing until it is complete. In full-text mode fzf does not
# match (disable-search), and each change to the query reloads the rows from
# _claude_cmds_search. The ctrl-r transform reads the mode from the prompt, the
# same way as the picker in atuin.zsh.
#
# fzf runs reload, transform and preview commands in a new shell, which does
# not have these functions. $run starts zsh, sources this file again (it only
# defines functions) and calls a function by name.
function _claude_cmds_pick() {
  emulate -L zsh
  setopt pipefail

  local -x _CLAUDE_CMDS_LIB=${functions_source[_claude_cmds_pick]}
  local run='zsh -fc '\''source -- "$_CLAUDE_CMDS_LIB" && "$@"'\'' zsh'

  # A file, not a variable, because _claude_cmds_search runs in another
  # process and reads the rows to turn search hits back into rows.
  local -x _CLAUDE_CMDS_ROWS
  _CLAUDE_CMDS_ROWS=$(mktemp "${TMPDIR:-/tmp}/claude_cmds.XXXXXX") || return
  {
    # fromdateiso8601 rejects fractional seconds and "+00:00". atuin prints
    # every time in UTC, so the first 19 characters plus "Z" are the same time.
    atuin threads list --style ndjson | jq -nr --arg home "$HOME" '
      [inputs
        | select(.harness == "claude-code" and .parent_kind != "subagent")
        | {id: .session_id,
           when: (.updated_at[0:19] + "Z" | fromdateiso8601
                  | strflocaltime("%m-%d %H:%M")),
           dir: (.cwd // ""
                 | if startswith($home) then "~" + ltrimstr($home) else . end
                 | if length > 32 then ".." + .[-30:] else . end),
           text: ([.title, .preview] | map(select(. != null and . != ""))
                  | join(" · ") | gsub("\\s+"; " ") | .[0:300])}]
      | (map(.dir | length) | max // 0) as $w
      | .[] | [.id, .when, .dir + " " * ($w - (.dir | length) + 1), .text]
      | join("\t")' >|"$_CLAUDE_CMDS_ROWS" || return

    local -x _CLAUDE_CMDS_TO_TEXT="change-prompt(text> )+disable-search+rebind(change)+reload($run _claude_cmds_search)"
    local -x _CLAUDE_CMDS_TO_TITLE='change-prompt(title> )+enable-search+unbind(change)+reload(cat -- "$_CLAUDE_CMDS_ROWS")'

    fzf --delimiter='\t' --with-nth=2.. --accept-nth=1 --tabstop=1 \
      --scheme=history --height=80% --prompt='title> ' \
      --header='ctrl-r: match titles / search the full text' \
      --preview="$run _claude_cmds_preview {1}" \
      --preview-window='right,60%,wrap,<120(down,60%,wrap)' \
      --bind='start:unbind(change)' \
      --bind="change:reload($run _claude_cmds_search)" \
      --bind='ctrl-r:transform:case $FZF_PROMPT in
          title*) printf %s "$_CLAUDE_CMDS_TO_TEXT" ;;
          *) printf %s "$_CLAUDE_CMDS_TO_TITLE" ;;
        esac' <"$_CLAUDE_CMDS_ROWS"
  } always {
    rm -f -- "$_CLAUDE_CMDS_ROWS"
  }
}

# The rows of the sessions that atuin's full-text search finds for the fzf
# query, most relevant first. A hit in a subagent's thread stands for its
# parent session, which has the row. A query that atuin rejects gives no rows.
function _claude_cmds_search() {
  emulate -L zsh
  setopt pipefail

  local -a words=(${=FZF_QUERY})
  if ((!${#words})); then
    cat -- "$_CLAUDE_CMDS_ROWS"
    return
  fi

  atuin threads search --harness claude-code --limit 0 --style ndjson \
    -- "${words[@]}" 2>/dev/null |
    jq -nr --rawfile rows "$_CLAUDE_CMDS_ROWS" '
      ($rows | split("\n") | map(select(. != "") | {key: split("\t")[0], value: .})
       | from_entries) as $row
      | reduce (inputs | .session.parent.session_id // .session.session_id) as $id
          ([]; if any(.[]; . == $id) then . else . + [$id] end)
      | .[] | $row[.] // empty'
}

function _claude_cmds_preview() {
  claude_cmds "$1" | jq -r '
    if length == 0 then "No Bash commands." else
      .[] | (.timestamp[0:19] + "Z" | fromdateiso8601
             | strflocaltime("%m-%d %H:%M:%S")) as $t
      | "\u001b[90m\($t)\u001b[0m  \(.command)"
    end'
}
