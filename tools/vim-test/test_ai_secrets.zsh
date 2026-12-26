#!/usr/bin/env zsh
# Tests what may go to Claude: no text of a secret file, and nothing from a repo
# where the user turned the AI off.
# tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh ai_secrets

typeset -r unreadable='[a file whose name vim cannot read: left out]'

# vim_says <expression>
# Prints the value of a Vim expression that gives a list, one item on each line.
# A zsh that vim starts reads ~/.zshenv again and loses the environment of the
# test, so vim gets another shell.
function vim_says() {
  rm -f -- "$scratch/says"
  print -rl -- "call writefile($1, \$SEEN)" 'qa!' >"$scratch/says.vim"
  SEEN=$scratch/says SHELL=/bin/sh run_vim "$scratch/says.vim" || return
  cat -- "$scratch/says"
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

function patterns_are_the_rules() {
  local settings rules patterns
  settings=$(chezmoi execute-template --file \
    "$repo_root/dot_config/claude/settings.json.tmpl") || return
  rules=$(jq -r '.permissions.deny[]
    | select(startswith("Read(")) | .[5:-1]' <<<"$settings") || return
  patterns=$(vim_says 'vimai#secret_patterns()') || return
  [[ -n $rules ]] && same "$rules" "$patterns"
}

# each_is_secret <1 or 0> <name>...
# Tells if vimai#is_secret() gives this answer for each name, and prints the
# names with another answer.
function each_is_secret() {
  local wrong
  print -rl -- "${(@)argv[2,-1]}" >"$scratch/names"
  wrong=$(NAMES=$scratch/names vim_says \
    "filter(readfile(\$NAMES), {_, name -> vimai#is_secret(name) != $1})") \
    || return
  same '' "$wrong"
}

# case_repo
# Makes a git repo for one case, and sets $repo to its path, which has a space.
# The caller declares $repo.
function case_repo() {
  repo=$(mktemp -d "$scratch/a repo.XXXXXX") && new_repo "$repo"
}

# stage <repo> <name> <text> [<mode>]
# Puts a file in the index of the repo, but not in its folder. The sandbox of
# Claude Code refuses to read a file with a secret name, and git reads the
# index only.
function stage() {
  local blob
  blob=$(print -r -- "$3" | git -C "$1" hash-object -w --stdin) || return
  git -C "$1" update-index --add --cacheinfo "${4:-100644},$blob,$2"
}

# staged <repo> [<argument of git diff>...]
function staged() {
  git -C "$1" diff --cached "${(@)argv[2,-1]}"
}

# safe <diff>
# Prints what vimai#safe_diff() leaves of the diff.
function safe() {
  print -r -- "$1" >"$scratch/diff"
  DIFF=$scratch/diff vim_says 'vimai#safe_diff(readfile($DIFF))'
}

function left_out() {
  print -r -- "[$1: left out, because it can hold a secret]"
}

# A part can have its name only in its first line. That is so for a new mode,
# which the second diff here has.
function secret_part_leaves_its_name() {
  local repo name all part
  case_repo || return
  for name in .env a.pem secrets/x private_dot_env.tmpl; do
    stage "$repo" "$name" 'KEY=hunter2' || return
  done
  stage "$repo" a.txt $'one\ntwo' || return
  all=$(staged "$repo") && part=$(staged "$repo" -- a.txt) || return
  [[ $all == *hunter2* && $part == *+two* ]] || return
  same "$(left_out .env
    left_out a.pem
    print -r -- "$part"
    left_out private_dot_env.tmpl
    left_out secrets/x)" \
    "$(safe $'# ---- >8 ----\n# Do not modify this line.\n'"$all")" || return

  git -C "$repo" commit -q -m 'chore: add' || return
  stage "$repo" .env 'KEY=hunter2' 100755 || return
  same "$(left_out .env)" "$(safe "$(staged "$repo")")" || return
  merged_secret_part_leaves_its_name "$repo"
}

# merged_secret_part_leaves_its_name <repo>
# The diff of a merge has another first line, with one name and no prefix.
function merged_secret_part_leaves_its_name() {
  local text all part
  local -a trees
  for text in hunter1 hunter2 hunter3; do
    stage "$1" .env "$text" && stage "$1" 'a b.txt' "$text" || return
    trees+=("$(git -C "$1" write-tree)") || return
  done
  all=$(git -C "$1" diff --cc "${trees[@]}") || return
  part=$(git -C "$1" diff --cc "${trees[@]}" -- 'a b.txt') || return
  [[ $all == 'diff --cc .env'* && $part == 'diff --cc a b.txt'* ]] || return
  same "$(left_out .env
    print -r -- "$part")" "$(safe "$all")" || return
  same "$(left_out .env)" \
    "$(safe $'diff --combined .env\nindex 1,2..3\n@@@ -1,1 -1,1 +1,1 @@@')"
}

function renamed_secret_stays_out() {
  local repo all
  case_repo || return
  stage "$repo" .env "$(print -l -- KEY={1..20})" \
    && git -C "$repo" commit -q -m 'chore: add' \
    && git -C "$repo" update-index --force-remove .env \
    && stage "$repo" b.txt "$(print -l -- KEY={1..19} KEY=hunter2)" || return
  all=$(staged "$repo") || return
  [[ $all == *'rename from .env'*hunter2* ]] || return
  same "$(left_out .env)" "$(safe "$all")"
}

# git puts a name with a tab in double quotes. With no prefixes, the first
# folder of a path can look like one.
function unreadable_name_stays_out() {
  local repo all name
  case_repo || return
  stage "$repo" $'a\tb.txt' 'KEY=hunter2' || return
  all=$(staged "$repo") || return
  [[ $all == *'+++ "b/a\tb.txt"'* ]] || return
  same "$unreadable" "$(safe "$all")" || return

  git -C "$repo" commit -q -m 'chore: add' || return
  stage "$repo" $'a\tb.txt' 'KEY=hunter2' 100755 || return
  same "$unreadable" "$(safe "$(staged "$repo")")" || return

  for name in c.txt b/c.txt; do
    case_repo && stage "$repo" "$name" 'KEY=hunter2' || return
    same "$unreadable" "$(safe "$(staged "$repo" --no-prefix)")" || return
  done
}

function line_like_a_name_changes_nothing() {
  local repo all
  case_repo || return
  stage "$repo" a.txt $'one\n-- a/.env\ntwo' \
    && git -C "$repo" commit -q -m 'chore: add' \
    && stage "$repo" a.txt $'one\n++ b/.env\ntwo' || return
  all=$(staged "$repo") || return
  [[ $all == *$'\n--- a/.env\n+++ b/.env\n'* ]] || return
  same "$all" "$(safe "$all")"
}

# In the name of the second file, the text between the two names is there too.
function binary_file_keeps_its_header() {
  local repo all name
  for name in 'a.png' 'a b/a b/c.png'; do
    case_repo && stage "$repo" "$name" $'\0' || return
    all=$(staged "$repo") || return
    [[ $all == *$'\nBinary files '* ]] || return
    same "$all" "$(safe "$all")" || return
  done
}

# ai_is <1 or 0> <lines for .git/config>...
# Tells if vimai#is_enabled() gives this answer for a folder of a repo with
# these lines in its config. Each argument is the config of one more repo.
function ai_is() {
  local lines answer repo
  for lines in "${(@)argv[2,-1]}"; do
    case_repo && mkdir -- "$repo/sub" || return
    print -r -- "$lines" >>"$repo/.git/config"
    answer=$(FOLDER=$repo/sub \
      vim_says '[vimai#is_enabled($FOLDER) ? 1 : 0]') || return
    same "$1" "$answer" || return
  done
}

check 'the patterns are those of the Claude settings' patterns_are_the_rules
check 'secret names are secret' each_is_secret 1 \
  .env a/.env.local .env.d/a a.pem x/secrets/y token .aws/credentials \
  private_dot_env.tmpl encrypted_private_dot_env.tmpl.age dot_ssh/config \
  private_dot_aws/credentials dot_config/gh/private_hosts.yml .ENV \
  "$scratch/.env"
check 'other names are not secret' each_is_secret 0 \
  README.md tokens.md environment.txt dot_zshenv.tmpl secrets.md
check 'a secret part leaves only its name' secret_part_leaves_its_name
check 'a renamed secret file stays out' renamed_secret_stays_out
check 'a name that vim cannot read stays out' unreadable_name_stays_out
check 'a line that looks like a name changes nothing' \
  line_like_a_name_changes_nothing
check 'a binary file keeps its header' binary_file_keeps_its_header
check 'false turns the AI off in a repo' ai_is 0 \
  $'[vim-ai]\n\tenabled = false' $'[vim-ai]\n\tenabled = off'
check 'no value means on' ai_is 1 '' $'[vim-ai]\n\tenabled = true'
check 'a value that git cannot read means off' \
  ai_is 0 $'[vim-ai]\n\tenabled = maybe'
