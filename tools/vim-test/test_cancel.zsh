#!/usr/bin/env zsh
# Tests the start and the end of vim for a commit message: the space of the
# prefix comes back, and vim cancels the commit when it ends without a save.
# tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh cancel

typeset -r prefix=$'feat(x): \n\n# a comment'
typeset -r full=$'Merge branch \'a\'\n\n# a comment'
typeset -r empty_with_diff='
# a comment
# ------------------------ >8 ------------------------
# Do not modify or remove the line above.
diff --git a/a.txt b/a.txt
+two'
typeset -r edit="call setline(1, 'feat(x): add')"

# new_message <text>
# Makes a commit message file in its own folder, and sets $message to its path.
# The caller declares $message.
function new_message() {
  local folder
  folder=$(mktemp -d "$scratch/case.XXXXXX") || return
  message=$folder/COMMIT_EDITMSG
  print -r -- "$1" >"$message"
}

# shows <expected> <text> <expression>
# In a message with the text, the vim expression has the expected value.
function shows() {
  local message
  new_message "$2" || return
  print -r -- "call writefile([string($3)], \$SEEN)" >"$message.vim"
  print -r -- cquit >>"$message.vim"
  SEEN=$message.seen run_vim "$message.vim" "$message"
  [[ "$(<"$message.seen")" == "$1" ]]
}

# exit_code <file> <command>...
# Opens the file in vim, runs the commands, and sets $code to the exit code of
# vim. The last command must end vim. When it does not, vim ends later with an
# error, which looks like a cancel, so this function fails then.
function exit_code() {
  local file=$1
  shift
  print -rl -- "$@" 'call writefile([], $STAYED)' >"$message.vim"
  STAYED=$message.stayed run_vim "$message.vim" "$file"
  code=$?
  [[ ! -e $message.stayed ]]
}

# cancels <text> <command>...
function cancels() {
  local message
  integer code
  new_message "$1" || return
  exit_code "$message" "${(@)argv[2,-1]}" && ((code != 0))
}

# accepts <text> <command>...
function accepts() {
  local message
  integer code
  new_message "$1" || return
  exit_code "$message" "${(@)argv[2,-1]}" && ((code == 0))
}

# saves <text> <command>...
# vim ends with 0, and line 1 of the file is the text that $edit types.
function saves() {
  local message
  integer code
  new_message "$1" || return
  exit_code "$message" "${(@)argv[2,-1]}" \
    && ((code == 0)) \
    && [[ "$(head -n 1 "$message")" == 'feat(x): add' ]]
}

function insert_mode_only_after_a_prefix() {
  shows 1 "$prefix" "exists('#VimEnter#<buffer>')" \
    && shows 0 "$full" "exists('#VimEnter#<buffer>')"
}

function running_vim_does_not_cancel() {
  local message
  integer code
  new_message "$full" || return
  print -r -- text >"$message.other"
  exit_code "$message.other" "edit $message" "$edit" 'qall!' && ((code == 0))
}

check 'the space comes back' \
  shows "['feat(x): ', 0]" $'feat(x):\n\n# a comment' '[getline(1), &modified]'
check 'insert mode starts after a prefix' insert_mode_only_after_a_prefix
# Only spellbadword() with no text, which reads the buffer, wants a capital. It
# starts at the cursor, and vim runs the script with the cursor on line 0.
check 'feat is not a spelling error' \
  shows "[1, 0, ['', '']]" $'feat(x): add\n\n# a comment' \
  '[&spell, cursor(1, 1), spellbadword()]'

check 'prefix, :q' cancels "$prefix" quit
check 'prefix, :q!' cancels "$prefix" 'quit!'
check 'empty, :q' cancels $'\n# a comment' quit
check 'prefix, edit, :q!' cancels "$prefix" "$edit" 'quit!'
check 'prefix, edit, :qa!' cancels "$prefix" "$edit" 'qall!'
check 'prefix, edit, ZQ' cancels "$prefix" "$edit" 'normal! ZQ'
check 'prefix, edit, :wq' saves "$prefix" "$edit" wq
check 'prefix, edit, ZZ' saves "$prefix" "$edit" 'normal! ZZ'
check 'full, :q' accepts "$full" quit
check 'full, :x' accepts "$full" xit
check 'full, edit, :q!' cancels "$full" "$edit" 'quit!'
check 'full, :cq' cancels "$full" cquit
# git writes a comment on line 1 here, so the message part has no lines.
check 'squash, :q' \
  accepts $'# This is a combination of 2 commits.\n\nfeat: one' quit
check 'squash with no text, :q' \
  cancels $'# This is a combination of 2 commits.\n\n# a comment' quit
# The diff of commit.verbose has no comment character, but it is not a message.
check 'empty with a diff, :q' cancels "$empty_with_diff" quit
check 'saved, edit, :q!' \
  saves "$prefix" "$edit" write "call setline(1, 'feat(x): more')" 'quit!'
check 'another comment character' cancels $'feat(x): \n\n; a comment' quit
check 'a running vim does not cancel' running_vim_does_not_cancel
