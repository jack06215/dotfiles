#!/usr/bin/env zsh
# Tests that Tab lists the types and the scopes on line 1 of a commit message.
# tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh tab

typeset -r all_types='feat fix docs style refactor perf test build ci chore'\
' revert'
typeset -r rest=$'\n\n# a comment'
typeset -r scope_repo=$scratch/scopes

# Keys that open the list, take its first word and accept it.
typeset -r take_first='A\<Tab>\<C-n>\<C-y>\<Esc>'

# lists <words> <result> <folder> <text> <keys>
# Opens a message with the text in vim in the folder, and types the keys. The
# last list that vim opens has the words, the buffer then has the result, and
# there is no error. With no words, no list opens.
# A zsh that vim starts reads ~/.zshenv again and loses the environment of the
# test, so vim gets another shell.
function lists() {
  local work
  work=$(mktemp -d "$scratch/case.XXXXXX") || return
  print -r -- "$4" >"$work/COMMIT_EDITMSG"
  # The list is closed when feedkeys() returns.
  cat >"$work/keys.vim" <<EOF
let g:words = []
autocmd CompleteChanged *
      \\ let g:words = map(complete_info(['items']).items, 'v:val.word')
let v:errmsg = ''
call feedkeys("$5", 'tx')
call writefile([join(g:words), v:errmsg] + getline(1, '\$'), \$SEEN)
cquit!
EOF
  (
    cd -- "$3" || return
    SEEN=$work/seen SHELL=/bin/sh \
      run_vim "$work/keys.vim" "$work/COMMIT_EDITMSG"
  )
  [[ "$(<"$work/seen")" == "$1"$'\n\n'"$2" ]]
}

# make_scope_repo
# Makes the repo $scope_repo. Its scopes are vim (3), git (1) and zsh (1), and
# zsh is the last one.
function make_scope_repo() {
  local subject
  new_repo "$scope_repo" || return
  for subject in 'feat(vim): a' 'fix(vim)!: b' 'docs(vim): c' 'feat(git): d' \
    'fix(zsh): e' 'docs: write feat(no): f'; do
    git -C "$scope_repo" commit -q --allow-empty -m "$subject" || return
  done
}

# gcm_types
# Prints the types that `gcm` offers, on one line.
function gcm_types() {
  local text
  local -a entries
  text=$(<"$repo_root/dot_config/zsh/src/git.zsh")
  text=${text#*$'\n_GIT_COMMIT_TYPES=('}
  text=${text%%$'\n)'*}
  # Split the text into words as zsh does, without its comments.
  entries=("${(@Q)${(Z:Cn:)text}}")
  print -r -- "${(@)entries%% *}"
}

function no_commit_gives_no_error() {
  git init -q "$scratch/empty" || return
  lists '' "feat( $rest" "$scratch/empty" "feat($rest" 'A\<Tab>\<Esc>'
}

make_scope_repo

check 'an empty line lists all types' \
  lists "$all_types" "feat$rest" "$scratch" "$rest" "$take_first"
check 'the types are those of gcm' \
  lists "$(gcm_types)" "feat$rest" "$scratch" "$rest" "$take_first"
check 'a second Tab takes the first type' \
  lists 'feat fix' "feat$rest" "$scratch" "$rest" \
  'Af\<Tab>\<Tab>\<C-y>\<Esc>'
check 'the brackets list the scopes in order' \
  lists 'vim zsh git' "feat(vim$rest" "$scope_repo" "feat($rest" "$take_first"
check 'a typed letter filters the scopes' \
  lists git "feat(git$rest" "$scope_repo" "feat(g$rest" "$take_first"
# The width of a Tab is 2, so it adds one space at an odd position.
check 'Tab after the colon is a Tab' \
  lists '' "feat(vim):  $rest" "$scope_repo" "feat(vim): $rest" \
  'A\<Tab>\<Esc>'
check 'Tab on line 2 is a Tab' \
  lists '' $'feat(x): add\nf \n# a comment' "$scratch" "feat(x): add$rest" \
  'jAf\<Tab>\<Esc>'
check 'a repo with no commit gives no error' no_commit_gives_no_error
