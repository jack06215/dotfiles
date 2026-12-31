#!/usr/bin/env zsh
# Runs the tests of the launchers in claude.zsh: each test_*.zsh beside this
# file, all at the same time. It prints one line for a test file that passes,
# after each line of it that starts with "skip ", and the whole output of one
# that fails. Their files are in one temporary folder, which stays when a test
# file fails.
#
#   zsh tools/claude-test/run.zsh

emulate -R zsh
# A sandbox can refuse the nice() call of bg_nice, and zsh prints an error.
setopt no_bg_nice

typeset -r folder=${0:A:h}

# main
# Runs the test files, and prints their results in order.
function main() {
  local work name last line
  local -a names pids
  local -i i failed=0

  names=("$folder"/test_*.zsh(:t:r))
  work=$(mktemp -d "${${TMPDIR:-/tmp}%/}/claude-test.XXXXXX") || return 1
  for name in "${names[@]}"; do
    TMPDIR=$work zsh "$folder/$name.zsh" </dev/null >"$work/$name.out" 2>&1 &
    pids+=($!)
  done

  for ((i = 1; i <= ${#names}; i++)); do
    name=${names[i]}
    # The exit code alone does not show a test file that ended too early.
    if wait "${pids[i]}" \
      && last=$(tail -n 1 "$work/$name.out") \
      && [[ $last == <1->' of '<1->' assertions passed.' ]]; then
      while IFS= read -r line; do
        if [[ $line == 'skip '* ]]; then
          print -r -- "skip  $name: ${line#skip }"
        fi
      done <"$work/$name.out"
      print -r -- "ok    $name: $last"
    else
      failed+=1
      print -r -- "FAIL  $name"
      cat -- "$work/$name.out"
    fi
  done

  if ((failed > 0)); then
    print -r -- "The files of the tests are in $work"
  else
    rm -rf -- "$work"
  fi
  ((failed == 0))
}

main "$@"
