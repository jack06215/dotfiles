#!/usr/bin/env zsh
# Tests that the editor of a commit shows the staged diff, in the colours of
# vim's git syntax. tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh diff

# Writes the buffer and the syntax name of the line `+two` to files, and then
# cancels the commit.
cat >"$scratch/see.vim" <<'EOF'
call writefile(getline(1, '$'), $SEEN .. '.lines')
let s:line = search('^+two$', 'nw')
call writefile([synIDattr(synID(s:line, 1, 0), 'name')], $SEEN .. '.syntax')
cquit
EOF

# repo_with_two <folder>
# Makes a repo where the line `two` is staged in a.txt.
function repo_with_two() {
  new_repo "$1" \
    && print -r -- two >>"$1/a.txt" \
    && git -C "$1" add a.txt
}

# shows_diff <folder> <git commit argument>...
# The editor of `git commit` has the diff in colour, and quitting it with an
# error makes no commit. The buffer stays in <folder>.lines.
function shows_diff() {
  local repo=$1 before after
  shift
  repo_with_two "$repo" || return
  before=$(git -C "$repo" rev-parse HEAD) || return
  if SEEN=$repo EDITOR=$(editor_with "$scratch/see.vim") \
    git -C "$repo" commit "$@" </dev/null >"$repo.out" 2>"$repo.err"; then
    print -r -- 'git made a commit, but the editor ended with an error'
    return 1
  fi
  after=$(git -C "$repo" rev-parse HEAD) || return
  [[ $after == "$before" && "$(<"$repo.syntax")" == diffAdded ]]
}

function amend_shows_whole_commit() {
  shows_diff "$scratch/amend" --amend \
    && grep -qx -- '+one' "$scratch/amend.lines"
}

function stdin_message_has_no_diff() {
  local repo=$scratch/stdin message=$'feat: add two\n\nThe body.'
  repo_with_two "$repo" || return
  print -r -- "$message" \
    | git -C "$repo" commit -q --cleanup=strip -F - || return
  [[ "$(git -C "$repo" log -1 --format=%B)" == "$message" ]]
}

print -r -- $'feat(x): \n\n# :wq to commit' >"$scratch/message"

check 'commit shows the diff in colour' shows_diff "$scratch/commit"
check 'amend shows the diff in colour' amend_shows_whole_commit
check 'edit from a file shows the diff in colour' \
  shows_diff "$scratch/file" --edit -F "$scratch/message"
check 'a message from stdin has no diff' stdin_message_has_no_diff
