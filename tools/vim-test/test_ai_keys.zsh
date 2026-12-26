#!/usr/bin/env zsh
# Tests the key <leader>ac of a commit message, which asks Claude for a draft,
# and the hint about it in lazygit. A false claude, which is first in PATH,
# takes the place of the real one. tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh ai_keys

# It is a sh script, because zsh reads ~/.zshenv and loses the environment of
# the test. A zsh that vim starts does the same, so vim gets another shell.
cat >"$scratch/bin/claude" <<'EOF'
#!/bin/sh
: >"$SEEN.ran"
cat >/dev/null
printf '%s\n' '{"is_error": false, "result": "feat: add two"}'
EOF
chmod +x "$scratch/bin/claude"
export SHELL=/bin/sh

print -r -- one >"$scratch/text.txt"
print -r -- 'feat: x' >"$scratch/COMMIT_EDITMSG"

# No job has the key `-`, so is_free() stops none. Its message in each turn
# would fill the screen, and vim would then wait for a key.
cat >"$scratch/press.vim" <<'EOF'
call feedkeys("\<Space>ac", 'x')
for s:turn in range(200)
  silent let s:is_free = vimai#is_free('-')
  if s:is_free
    wq
  endif
  sleep 50m
endfor
cquit
EOF

# VimEnter is the last event of the start, and comes after this file.
cat >"$scratch/leave.vim" <<'EOF'
function! s:Leave() abort
  sleep 500m
  " The function exists only after a key, because it is autoload code.
  call writefile([maparg('<Space>ac', 'n'), exists('*vimai#draft')],
        \ $SEEN .. '.left')
  qa!
endfunction
autocmd VimEnter * call s:Leave()
EOF

# The text file comes second in the same vim, because only then does a mapping
# that the message makes for all buffers show.
cat >"$scratch/both.vim" <<'EOF'
let s:in_message = maparg('<Space>ac', 'n')
next
call writefile([&filetype, s:in_message, maparg('<Space>ac', 'n')], $SEEN)
qa!
EOF

cat >"$scratch/look.vim" <<'EOF'
call writefile([&filetype, executable('claude'), maparg('<Space>ac', 'n')],
      \ $SEEN)
call writefile(split(execute('messages'), "\n"), $SEEN .. '.messages')
qa!
EOF

# commit_with <folder> <vim script>
# Makes a repo where the line `two` is staged in a.txt, and runs the script in
# the editor of a real `git commit`. The files that the run writes are beside
# the folder.
function commit_with() {
  new_repo "$1" \
    && print -r -- two >>"$1/a.txt" \
    && git -C "$1" add a.txt || return
  # vim reads its input before VimEnter, and ends when there is none. zsh does
  # not wait for the end of the sleep.
  SEEN=$1 EDITOR=$(editor_with "$2") \
    git -C "$1" commit -q --edit -m 'the hint' < <(sleep 10) >/dev/null \
    2>"$scratch/vim.err"
}

function key_writes_a_draft() {
  local repo=$scratch/press
  commit_with "$repo" "$scratch/press.vim" || return
  [[ -e $repo.ran \
    && "$(git -C "$repo" log -1 --format=%B)" == 'feat: add two' ]]
}

function key_is_only_in_a_message() {
  local -a seen
  SEEN=$scratch/both run_vim "$scratch/both.vim" \
    "$scratch/COMMIT_EDITMSG" "$scratch/text.txt" || return
  seen=("${(@f)$(<"$scratch/both")}")
  [[ ${seen[1]} == text && -n ${seen[2]} && -z ${seen[3]} ]]
}

function no_claude_no_key() {
  PATH=/usr/bin:/bin SEEN=$scratch/look \
    run_vim "$scratch/look.vim" "$scratch/COMMIT_EDITMSG" || return
  # The colon keeps the name of the temporary folder from looking like an error.
  if grep -E 'E[0-9]+:' "$scratch/look.messages"; then
    return 1
  fi
  [[ "$(<"$scratch/look")" == $'gitcommit\n0' ]]
}

function start_runs_no_claude() {
  local repo=$scratch/leave
  local -a seen
  commit_with "$repo" "$scratch/leave.vim" || return
  seen=("${(@f)$(<"$repo.left")}")
  [[ -n ${seen[1]} && ${seen[2]} == 0 && ! -e $repo.ran ]]
}

# The \n is two characters here, because printf in the command makes the lines.
function lazygit_shows_the_hint() {
  local config
  config=$(chezmoi execute-template --file \
    "$repo_root/dot_config/lazygit/config.yml.tmpl") || return
  config=${config#*- key: \"c\"}
  config=${config%%- key: *}
  [[ $config == *'printf "%s\n\n# :wq to commit, :q! to cancel\n'\
'# <Space>ac for a draft from Claude\n" '* ]]
}

check 'the key writes a draft' key_writes_a_draft
check 'the key is only in a commit message' key_is_only_in_a_message
check 'no claude gives no key and no error' no_claude_no_key
check 'Claude starts only after a key' start_runs_no_claude
check 'lazygit shows the hint' lazygit_shows_the_hint
