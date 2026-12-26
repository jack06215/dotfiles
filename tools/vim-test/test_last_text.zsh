#!/usr/bin/env zsh
# Tests that <leader>gm puts the last commit text of the repo in the buffer.
# tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh last_text

typeset -r text=$'feat(x): add a\n\nThe body.'
typeset -r empty=$'\n# a comment'
typeset -r in_git=.git/COMMIT_EDITMSG
# What git writes for a squash of two commits, with commit.verbose.
typeset -r squash='# This is a combination of 2 commits.
# This is the 1st commit message:

feat: one

# This is the commit message #2:

feat: two

# Please enter the commit message for your changes.
# ------------------------ >8 ------------------------
# Do not modify or remove the line above.
diff --git a/a.txt b/a.txt
+two'

# Commands of vim. $see adds the position of the cursor and the lines of the
# buffer to the file $SEEN.
typeset -r type_text='call append(0, ["feat(x): add a", "", "The body."])'
typeset -r press='call feedkeys("\<Space>gm", "x")'
typeset -r see='call writefile([line(".") .. "," .. col(".")]
      \ + getline(1, "$"), $SEEN, "a")'

# case_repo
# Makes a git repo for one case, and sets $repo to its path. The caller declares
# $repo.
function case_repo() {
  repo=$(mktemp -d "$scratch/repo.XXXXXX") && new_repo "$repo"
}

# open_message <repo> <file> <text> <command>...
# Writes the text to the message file, opens it in vim in the folder of the
# repo, and runs the commands. The last command must end vim.
# A zsh that vim starts reads ~/.zshenv again and loses the environment of the
# test, so vim gets another shell.
function open_message() {
  local repo=$1 file=$2
  print -rl -- "${(@)argv[4,-1]}" >"$repo.vim"
  rm -f -- "$repo.seen"
  (
    cd -- "$repo" || return
    print -r -- "$3" >"$file" || return
    SEEN=$repo.seen SHELL=/bin/sh run_vim "$repo.vim" "$file"
  )
}

# type_and_leave <repo> <command>
# Types the text in an empty message of the repo, and ends vim with the command.
function type_and_leave() {
  open_message "$1" "$in_git" "$empty" "$type_text" "$2"
}

# sees <expected> <repo> <file> <text> <command>...
# In a message with the text, the commands write the expected value to $SEEN.
function sees() {
  open_message "${(@)argv[2,-1]}" 'cquit!'
  [[ "$(<"$2.seen")" == "$1" ]]
}

# finds_text <repo> <file>
# The key puts the text in an empty message, and the cursor on its first
# character. Line 1 is empty, so the key adds no empty line.
function finds_text() {
  sees $'1,1\n'"$text"$'\n'"$empty" "$1" "$2" "$empty" \
    'normal! G$' "$press" "$see"
}

# comes_back_after <command>
function comes_back_after() {
  local repo
  case_repo || return
  type_and_leave "$repo" "$1"
  finds_text "$repo" "$in_git"
}

function goes_above_a_prefix() {
  local repo prefix=$'fix(y): \n\n# a comment'
  case_repo || return
  type_and_leave "$repo" wq
  sees $'1,1\n'"$text"$'\n\n'"$prefix" "$repo" "$in_git" "$prefix" \
    "$press" "$see"
}

# After the undo, vim puts the cursor back after the prefix, where it was.
function one_undo_takes_it_out() {
  local repo prefix=$'fix(y): \n\n# a comment'
  case_repo || return
  type_and_leave "$repo" wq
  sees $'1,1\n'"$text"$'\n\n'"$prefix"$'\n1,8\n'"$prefix" \
    "$repo" "$in_git" "$prefix" "$press" "$see" 'normal! u' "$see"
}

function prefix_replaces_nothing() {
  local repo
  case_repo || return
  type_and_leave "$repo" wq
  open_message "$repo" "$in_git" $'feat(x): \n\n# a comment' quit
  finds_text "$repo" "$in_git"
}

# squash_comes_back <expected> <command>...
# The commands end vim in the message of a squash. The key then brings back the
# text that git takes from it: no comments, and no diff.
function squash_comes_back() {
  local repo
  case_repo || return
  open_message "$repo" "$in_git" "$squash" "${(@)argv[2,-1]}"
  sees $'1,1\n'"$1"$'\n'"$empty" "$repo" "$in_git" "$empty" "$press" "$see"
}

# The name of the git folder has a symbolic link here, and git prints it
# without one.
function outside_file_finds_it() {
  local repo folder
  case_repo || return
  ln -s -- "$repo" "$repo.link" || return
  folder=$(mktemp -d "$scratch/message.XXXXXX") || return
  open_message "$repo" "$repo.link/$in_git" "$empty" "$type_text" wq
  finds_text "$repo" "$folder/COMMIT_EDITMSG"
}

function another_repo_has_its_own() {
  local repo first
  case_repo || return
  first=$repo
  case_repo || return
  type_and_leave "$first" wq
  sees $'No earlier commit text\n1,1\n'"$empty" "$repo" "$in_git" "$empty" \
    "let g:said = execute('$press')" \
    'call writefile([trim(g:said)], $SEEN)' "$see" \
    && finds_text "$first" "$in_git"
}

function only_the_user_can_read_it() {
  local repo
  case_repo || return
  local -x XDG_STATE_HOME=$repo.state
  # A strict umask would hide a missing mode.
  (umask 022 && type_and_leave "$repo" wq)
  sees $'rwx------\nrw-------' "$repo" "$in_git" "$empty" \
    'let g:folder = $XDG_STATE_HOME .. "/vim/commit"' \
    'let g:file = g:folder .. "/" .. sha256(getcwd() .. "/.git") .. ".txt"' \
    'call writefile([getfperm(g:folder), getfperm(g:file)], $SEEN)'
}

check 'a saved text comes back' comes_back_after wq
check 'a cancelled text comes back' comes_back_after 'quit!'
check 'a text comes back after :cq' comes_back_after cquit
check 'the text goes above a prefix' goes_above_a_prefix
check 'one undo takes the text out' one_undo_takes_it_out
check 'a bare prefix replaces nothing' prefix_replaces_nothing
check 'a squash text comes back' \
  squash_comes_back $'feat: one\n\nfeat: two' wq
check 'a cancelled squash text comes back' \
  squash_comes_back $'feat: one\n\nfeat: two' cquit
check 'a line above a squash text comes back with it' \
  squash_comes_back $'feat: both\n\nfeat: one\n\nfeat: two' \
  'call append(0, "feat: both")' wq
check 'a file outside the git folder finds the text' outside_file_finds_it
check 'another repo has its own text' another_repo_has_its_own
check 'only the user can read the text' only_the_user_can_read_it
