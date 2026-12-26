#!/usr/bin/env zsh
# Tests the key `c` of lazygit: its command opens $EDITOR on the type prefix
# with the staged diff, and quitting without a save makes no commit. The command
# comes from the real config. tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh lazygit

# Writes the buffer and the syntax name of the line `+two` to files.
cat >"$scratch/see.vim" <<'EOF'
call writefile(getline(1, '$'), $SEEN .. '.lines')
let s:line = search('^+two$', 'nw')
call writefile([synIDattr(synID(s:line, 1, 0), 'name')], $SEEN .. '.syntax')
cquit
EOF

# When `:q!` does not end vim, vim ends later with an error, which looks like a
# cancel. The file .stayed shows the difference.
cat >"$scratch/quit.vim" <<'EOF'
call writefile([], $SEEN .. '.opened')
quit!
call writefile([], $SEEN .. '.stayed')
EOF

cat >"$scratch/save.vim" <<'EOF'
call setline(1, getline(1) .. 'add two')
wq
EOF

cat >"$scratch/bin/pbcopy" <<'EOF'
#!/bin/sh
cat >"$SEEN.clipboard"
EOF
chmod +x "$scratch/bin/pbcopy"

# read_command
# Sets $lazygit_command to the command of the key `c`, with the fields of the
# form still in it.
function read_command() {
  local config
  local -a lines
  config=$(chezmoi execute-template --file \
    "$repo_root/dot_config/lazygit/config.yml.tmpl") || return
  lines=("${(@M)${(@f)config}:#*commit --edit -F*}")
  if ((${#lines} != 1)); then
    print -ru2 -- "${#lines} lines have 'commit --edit -F', and not 1"
    return 1
  fi
  lazygit_command=${lines[1]}
}

# press_c <folder> <scope> <vim script>
# Makes a repo where the line `two` is staged in a.txt, and runs the command in
# it, as lazygit does for the type feat and the scope. The files that the run
# writes are beside the folder, and <folder>.head has the commit from before the
# run. Returns the exit code of the command.
function press_c() {
  local repo=$1 scope=${2:+"($2)"} filled=$lazygit_command
  filled=${filled//'{{ .Form.Type }}'/feat}
  filled=${filled//'{{if .Form.Scope}}({{ .Form.Scope }}){{end}}'/$scope}
  if [[ $filled == *'{{'* ]]; then
    print -ru2 -- "the command has an unknown field: $filled"
    return 1
  fi
  print -r -- "$filled" >"$repo.bash"

  new_repo "$repo" \
    && print -r -- two >>"$repo/a.txt" \
    && git -C "$repo" add a.txt \
    && git -C "$repo" rev-parse HEAD >"$repo.head" || return
  (
    cd -- "$repo" || return
    SEEN=$repo EDITOR=$(editor_with "$3") \
      bash "$repo.bash" </dev/null >"$repo.out" 2>"$repo.err"
  )
}

function shows_prefix_and_diff() {
  [[ "$(head -n 1 "$scratch/scope.lines")" == 'feat(vim): ' \
    && "$(<"$scratch/scope.syntax")" == diffAdded ]]
}

function no_scope_has_no_brackets() {
  [[ "$(head -n 1 "$scratch/no_scope.lines")" == 'feat: ' ]]
}

function diff_is_no_comment() {
  grep -qx -- '+two' "$scratch/scope.lines" \
    && ! grep -q -e '^# +' -e '^# diff' "$scratch/scope.lines"
}

function quitting_makes_no_commit() {
  local repo=$scratch/quit
  if press_c "$repo" vim "$scratch/quit.vim"; then
    print -r -- 'the command ended with 0'
    return 1
  fi
  [[ -e $repo.opened && ! -e $repo.stayed ]] \
    && [[ "$(git -C "$repo" rev-parse HEAD)" == "$(<"$repo.head")" ]]
}

function saving_makes_a_clean_commit() {
  local repo=$scratch/save
  press_c "$repo" vim "$scratch/save.vim" || return
  [[ "$(git -C "$repo" log -1 --format=%B)" == 'feat(vim): add two' \
    && "$(git -C "$repo" show HEAD:a.txt)" == $'one\ntwo' ]]
}

typeset lazygit_command
if ! read_command; then
  print -ru2 -- 'cannot read the command of the key c from the lazygit config'
  return 1
fi

press_c "$scratch/scope" vim "$scratch/see.vim"
press_c "$scratch/no_scope" '' "$scratch/see.vim"

check 'the buffer has the prefix and the diff' shows_prefix_and_diff
check 'no scope gives no brackets' no_scope_has_no_brackets
check 'the diff is not a comment' diff_is_no_comment
check 'the clipboard has the diff' grep -qx -- '+two' "$scratch/scope.clipboard"
check 'quitting makes no commit' quitting_makes_no_commit
check 'saving makes a clean commit' saving_makes_a_clean_commit
