#!/usr/bin/env zsh
# Runs the vim tests of this repo: each test_*.zsh beside this file, or only
# the ones that you name. The tests use the vim config and the git config of
# the checkout, not the installed copies. Their files are in one temporary
# folder, which stays when a case fails.
#
#   zsh tools/vim-test/run.zsh              # all test files
#   zsh tools/vim-test/run.zsh diff tab     # test_diff.zsh and test_tab.zsh
#
# A test file is zsh code that calls `check` for each case. It can use check,
# new_repo, run_vim, editor_with, $repo_root and $scratch. It starts in the
# folder $scratch, with the environment that run_test_file sets.

emulate -R zsh
# A sandbox can refuse the nice() call of bg_nice, and zsh prints an error.
setopt typeset_silent no_bg_nice

typeset -r repo_root=${0:A:h:h:h}

# check <name> <command> [<argument>...]
# Runs the command as one case, and prints and counts the result. The count is
# in a file, so that a check in a subshell counts too.
function check() {
  if (($# > 1)) && "${(@)argv[2,-1]}"; then
    print -r -- "ok    $1"
    print -r -- ok >>"$results_file"
  else
    print -r -- "FAIL  $1"
    print -r -- FAIL >>"$results_file"
  fi
}

# new_repo <folder>
# Makes a git repo with the branch work and one commit, which adds a.txt.
function new_repo() {
  git init -q --initial-branch=work "$1" \
    && print -r -- one >"$1/a.txt" \
    && git -C "$1" add a.txt \
    && git -C "$1" commit -q -m 'chore: start'
}

# run_vim <script> <argument>...
# Runs vim with no terminal, and returns its exit code. vim ends when its input
# ends, so a script that forgets to quit cannot hang.
function run_vim() {
  vim --not-a-term -S "$@" </dev/null >/dev/null 2>"$scratch/vim.err"
}

# editor_with <script>
# Prints the value of EDITOR for a git command. git gives it to a shell.
function editor_with() {
  print -r -- "vim --not-a-term -S ${(q)1}"
}

# run_test_file <name> <work folder>
# Sources one test file. It changes the environment and the current folder, so
# run it in a subshell.
function run_test_file() {
  local scratch=$2/$1 results_file=$2/$1.results

  mkdir -p -- "$scratch/bin" "$scratch/config" "$scratch/state" || return
  ln -s -- "$repo_root/dot_config/vim" "$scratch/config/vim" || return
  # chezmoi reads its config from XDG_CONFIG_HOME, and a test can render a
  # template.
  ln -s -- "${XDG_CONFIG_HOME:-$HOME/.config}/chezmoi" \
    "$scratch/config/chezmoi" || return

  # The real config, less what needs a key, a daemon or a person.
  cat >"$scratch/gitconfig" <<EOF || return
[include]
  path = "$2/gitconfig.rendered"
[user]
  name = test
  email = test@example.invalid
[commit]
  gpgsign = false
[core]
  fsmonitor = false
[init]
  defaultBranch = work
EOF

  export XDG_CONFIG_HOME=$scratch/config
  # Without it, vim cannot write its history file in a sandbox, and ends with 1.
  # XDG_DATA_HOME does not change, because the vim plugins are there.
  export XDG_STATE_HOME=$scratch/state
  export TERM=xterm-256color
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=$scratch/gitconfig
  unset GIT_EDITOR VISUAL GIT_SEQUENCE_EDITOR GIT_DIR GIT_WORK_TREE \
    GIT_INDEX_FILE VIMINIT
  path=("$scratch/bin" $path)
  cd -- "$scratch" || return

  # `source` does not tell if the file ended early, with `return` or with a
  # syntax error. So source a copy that records its end. The line numbers in
  # error messages stay correct.
  {
    cat -- "$repo_root/tools/vim-test/test_$1.zsh"
    print -r -- $'\nprint -r -- end >>"$results_file"'
  } >"$2/test_$1.zsh" || return
  source "$2/test_$1.zsh"
}

# main [<name>...]
# Runs the test files at the same time, and prints their outputs in order.
function main() {
  local name
  local -a names
  if (($# > 0)); then
    names=("${(@u)@}")
    for name in "${names[@]}"; do
      if [[ ! -f $repo_root/tools/vim-test/test_$name.zsh ]]; then
        print -ru2 -- "run.zsh: no file tools/vim-test/test_$name.zsh"
        return 2
      fi
    done
  else
    names=("$repo_root"/tools/vim-test/test_*.zsh(:t:r))
    names=("${names[@]#test_}")
  fi

  local work
  work=$(mktemp -d "${${TMPDIR:-/tmp}%/}/vim-test.XXXXXX") || return 1
  # git prints paths with no symbolic link, and /var is one on macOS.
  work=${work:A}

  if ! chezmoi execute-template --file \
    "$repo_root/dot_config/git/config.tmpl" >"$work/gitconfig.rendered"; then
    print -ru2 -- 'run.zsh: cannot render dot_config/git/config.tmpl'
    rm -rf -- "$work"
    return 1
  fi

  local -a pids
  for name in "${names[@]}"; do
    : >"$work/$name.results"
    run_test_file "$name" "$work" </dev/null >"$work/$name.out" 2>&1 &
    pids+=($!)
  done
  wait "${pids[@]}"

  local -a results matches
  integer passed=0 failed=0
  for name in "${names[@]}"; do
    print -r -- "# $name"
    cat -- "$work/$name.out"
    results=("${(@f)$(<"$work/$name.results")}")
    matches=("${(@M)results:#ok}")
    passed+=${#matches}
    matches=("${(@M)results:#FAIL}")
    failed+=${#matches}
    if [[ ${results[-1]} != end ]]; then
      print -r -- "FAIL  test_$name.zsh ended before its last line"
      failed+=1
    elif ((${#results} == 1)); then
      print -r -- "FAIL  test_$name.zsh ran no case"
      failed+=1
    fi
  done

  if ((failed > 0)); then
    print -r -- "The files of the tests are in $work"
  else
    rm -rf -- "$work"
  fi
  print -r -- "$passed passed, $failed failed"
  ((failed == 0))
}

main "$@"
