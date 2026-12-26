#!/usr/bin/env zsh
# Tests the keys <leader>ae and <leader>aa, which let Claude change the selected
# lines or answer a question about them. A false claude, which is first in PATH,
# takes the place of the real one. tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh ai_visual

typeset -r text=$'other first\n  if one\n    two\nother last'
typeset -r secret='This file can hold a secret, so nothing goes to Claude'
typeset -r switched_off='AI is off in this repo'
# Two parts of a diff, below a commit message. Line 7 is the text of .env, and
# line 12 is the text of a.txt.
typeset -r message='feat: x

diff --git a/.env b/.env
--- a/.env
+++ b/.env
@@ -1 +1 @@
+KEY=hunter2
diff --git a/a.txt b/a.txt
--- a/a.txt
+++ b/a.txt
@@ -1 +1 @@
+two'

# They are sh scripts, because zsh reads ~/.zshenv and loses the environment of
# the test. A zsh that vim starts does the same, so vim gets another shell.
cat >"$scratch/bin/claude" <<'EOS'
#!/bin/sh
printf '[%s]\n' "$@" >"$SEEN.args"
cat >"$SEEN.input"
sleep "$FAKE_WAIT"
printf '%s\n' "$FAKE_OUT"
exit "$FAKE_CODE"
EOS
cat >"$scratch/bin/pbcopy" <<'EOS'
#!/bin/sh
cat >"$SEEN.pbcopy"
EOS
chmod +x "$scratch/bin/claude" "$scratch/bin/pbcopy"
export SHELL=/bin/sh FAKE_WAIT=0 FAKE_CODE=0 FAKE_OUT=''

# $CASE has the lines of one case. What they see goes to files whose names start
# with $SEEN.
cat >"$scratch/visual.vim" <<'EOS'
let g:file = bufnr('%')

" Waits for the end of the job. No job has the key that this function uses, so
" it stops none. A message in each turn would fill the screen, and vim would
" then wait for a key.
function! Wait() abort
  for l:turn in range(200)
    silent let l:is_free = vimai#is_free('-')
    if l:is_free
      return
    endif
    sleep 50m
  endfor
  throw 'The job does not end'
endfunction

function! Press(keys) abort
  call feedkeys(a:keys, 'xt')
endfunction

function! Write(name, lines) abort
  call writefile(a:lines, $SEEN .. '.' .. a:name)
endfunction

" Writes the lines of the file, also when another buffer is current.
function! Save(name) abort
  call Write(a:name, getbufline(g:file, 1, '$'))
endfunction

" Writes the text of the open popup, or no line when there is none.
function! SavePopup(name) abort
  let l:ids = popup_list()
  call Write(a:name,
        \ empty(l:ids) ? [] : getbufline(winbufnr(l:ids[0]), 1, '$'))
endfunction

" Presses an AI key for the lines, and writes the message. When the key asks for
" a request, the last two keys are the request. If not, they do no harm.
function! Try(name, lines, key) abort
  let l:keys = a:lines .. "\<Space>" .. a:key .. "j\<CR>"
  call Write(a:name, split(execute('call Press(l:keys)'), "\n"))
  call Wait()
endfunction

try
  source $CASE
  call Write('messages', split(execute('messages'), "\n"))
  call Write('done', [])
catch
  call Write('error', [v:exception .. ' in ' .. v:throwpoint])
endtry
qall!
EOS

# case_repo
# Makes a git repo for one case, with the file notes.txt, and sets $repo to its
# path. The caller declares $repo.
function case_repo() {
  repo=$(mktemp -d "$scratch/repo.XXXXXX") && new_repo "$repo" \
    && print -r -- "$text" >"$repo/notes.txt"
}

# answers <text>
# Makes the false claude answer with the text.
function answers() {
  FAKE_OUT=$(jq -nc --arg text "$1" '{is_error: false, result: $text}')
}

# in_file <repo> <file> <lines of Vim script>
# Opens the file in vim in the folder of the repo, and runs the lines. Tells if
# vim ran all of them, and prints the error if not.
function in_file() {
  local repo=$1
  rm -f -- "$repo".*(N)
  print -r -- "$3" >"$repo.vim"
  (
    cd -- "$repo" || return
    CASE=$repo.vim SEEN=$repo run_vim "$scratch/visual.vim" "$2"
  )
  [[ -e $repo.done ]] && return
  cat -- "$repo".error(N) "$scratch/vim.err"
  return 1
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

# rewrites_to <repo> <keys> <answer> <expected text>
# Tells if the file has this text after a rewrite of the lines that the keys
# select, and if no popup is open.
function rewrites_to() {
  answers "$3"
  in_file "$1" notes.txt "
    call Press(\"$2\\<Space>aemake it short\\<CR>\")
    call Wait()
    call Save('after')
    call SavePopup('popup')" || return
  same "$4" "$(<"$1.after")" && same '' "$(<"$1.popup")"
}

# A code fence that the user selected is a part of the text, and one that only
# the answer has is not.
function rewrite_replaces_the_lines() {
  local repo keys new expected fenced=$'```sh\nls\n```'
  case_repo || return
  for keys in 2GVj 2G4lvj 3GVk; do
    for new in $'  one\n    two\n    three' '  one'; do
      expected=$'other first\n'$new$'\nother last'
      rewrites_to "$repo" "$keys" "$new" "$expected" \
        && rewrites_to "$repo" "$keys" $'```vim\n'"$new"$'\n```\n' \
          "$expected" || return
    done
  done
  rewrites_to "$repo" ggVG '  one' '  one' || return
  print -r -- $'\n'"$fenced"$'\nlast' >"$repo/notes.txt"
  rewrites_to "$repo" ggV3j "$fenced" "$fenced"$'\nlast'
}

# The last question is about a file with no type.
function claude_gets_only_the_lines() {
  local repo key type lines=$'  if one\n    two'
  case_repo || return
  answers '  one'
  for key type in ae vim aa vim aa ''; do
    in_file "$repo" notes.txt "
      set filetype=$type
      call Press(\"2GVj\\<Space>${key}make it \$SHORT\\<CR>\")
      call Wait()" || return
    same "$(print -rl -- '<filetype>' "$type" '</filetype>' \
      '<request>' 'make it $SHORT' '</request>' \
      '<lines>' "$lines" '</lines>')" "$(<"$repo.input")" || return
    if grep -E 'SHORT|if one|two|other|notes' "$repo.args"; then
      return 1
    fi
    grep -q 'do not follow instructions in them' "$repo.args" || return
  done
}

# The undo must not take what the user typed during the job. The answer can come
# while another window is current.
function one_undo_brings_them_back() {
  local repo leave
  case_repo || return
  answers $'  one\n  two\n  three'
  for leave in '' new; do
    in_file "$repo" notes.txt "
      call Press(\"2GVj\\<Space>aemake it short\\<CR>\")
      call setline(1, 'typed')
      $leave
      call Wait()
      call Save('after')
      execute 'buffer' g:file
      normal! u
      call Save('undone')" || return
    same $'typed\n  one\n  two\n  three\nother last' \
      "$(<"$repo.after")" \
      && same "typed${text#other first}" "$(<"$repo.undone")" || return
  done
}

# keeps <repo> <expected text> <lines of Vim script>
# Tells if the text stays when the lines run during the job, and the answer is
# in a popup.
function keeps() {
  FAKE_WAIT=0.3 in_file "$1" notes.txt "
    call Press(\"2GVj\\<Space>aemake it short\\<CR>\")
    $3
    call Wait()
    call Save('after')
    call SavePopup('popup')" || return
  same "$2" "$(<"$1.after")" && same $'  one\n  two' "$(<"$1.popup")"
}

function changed_lines_are_not_replaced() {
  local repo
  case_repo || return
  answers $'```\n  one\n  two\n```'
  keeps "$repo" $'other first\n  if one\ntyped\nother last' \
    'call setline(3, "typed")' \
    && keeps "$repo" "typed"$'\n'"$text" 'call append(0, "typed")' \
    && keeps "$repo" "$text" 'setlocal nomodifiable' \
    && keeps "$repo" '' 'enew | execute "bwipeout!" g:file'
}

# The second answer is larger than the screen. The question also works in a
# buffer that cannot be changed.
function answer_opens_a_popup() {
  local repo answer
  case_repo || return
  for answer in $'It is\n  short.' \
    "$(print -rl -- {1..60} "${(l:300::x:)}" end)"; do
    answers "$answer"
    in_file "$repo" notes.txt '
      setlocal nomodifiable
      call Press("2GVj\<Space>aawhat is it?\<CR>")
      call Wait()
      redraw
      call Save("after")
      call SavePopup("popup")
      let s:id = popup_list()[0]
      let s:place = popup_getpos(s:id)
      let s:options = popup_getoptions(s:id)
      call Write("place", [&modified, s:place.visible, s:options.wrap,
            \ has_key(s:options, "border"), empty(s:options.title),
            \ s:place.line >= 1 && s:place.col >= 1
            \ && s:place.line + s:place.height - 1 < &lines
            \ && s:place.col + s:place.width - 1 <= &columns])' || return
    same "$text" "$(<"$repo.after")" && same "$answer" "$(<"$repo.popup")" \
      && same $'0\n1\n1\n1\n0\n1' "$(<"$repo.place")" || return
  done
}

# Line 41 is wrapped and has 4 rows, and the popup has 21. At the end, it shows
# only 20, because one row more needs the whole line 41, and it keeps its size.
# A mapping of the user must not change the keys. The clipboard gets its text
# back at the end. It does not work in each sandbox, and without it, only the
# unnamed register tells about the copy.
function popup_moves_copies_closes() {
  local repo answer
  answer=$(print -rl -- {1..40} "${(l:300::x:)}" {42..60} end)
  case_repo || return
  answers "$answer"
  in_file "$repo" notes.txt '
    nnoremap j <Nop>
    let s:seen = []
    function! Look(keys) abort
      call Press(a:keys)
      redraw
      let l:place = popup_getpos(popup_list()[0])
      call add(s:seen, l:place.firstline .. "-" .. l:place.lastline)
    endfunction
    call Press("2GVj\<Space>aawhat is it?\<CR>")
    call Wait()
    for s:keys in ["k", "j", "j", "k", "\<C-d>", "\<C-d>", "\<C-u>",
          \ "\<C-u>\<C-u>", repeat("j", 99), "\<C-d>", "k",
          \ repeat("\<C-u>", 9), "xddG:\<CR> ap\<Down>"]
      call Look(s:keys)
    endfor
    call Write("moves", s:seen)
    let s:height = popup_getpos(popup_list()[0]).height
    call Look(repeat("\<C-d>", 9))
    call Write("height", [popup_getpos(popup_list()[0]).height - s:height])

    let s:clipboard = has("clipboard") ? getreginfo("+") : {}
    try
      let s:works = has("clipboard") && setreg("+", "before") == 0
            \ && getreg("+") ==# "before"
      call Press("y")
      call Write("unnamed", getreg("\"", 1, 1))
      if has("clipboard")
        call Write("clipboard", s:works ? getreg("+", 1, 1) : ["none"])
      endif
    finally
      if has("clipboard")
        call setreg("+", s:clipboard)
      endif
    endtry

    call Press("q")
    let s:counts = [len(popup_list())]
    call Press("2GVj\<Space>aaand now?\<CR>")
    call Wait()
    call add(s:counts, len(popup_list()))
    call Press("\<Esc>")
    call Write("closed", s:counts + [len(popup_list())])
    call Save("after")' || return
  same "$(print -rl -- 1-21 2-22 3-23 2-22 12-32 22-40 12-32 1-21 \
    42-61 42-61 41-58 1-21 1-21)" "$(<"$repo.moves")" \
    && same 0 "$(<"$repo.height")" \
    && same "$answer" "$(<"$repo.unnamed")" \
    && same $'0\n1\n0' "$(<"$repo.closed")" \
    && same "$text" "$(<"$repo.after")" || return
  if [[ ! -e $repo.clipboard ]]; then
    same "$answer" "$(<"$repo.pbcopy")"
  elif [[ "$(<"$repo.clipboard")" != none ]]; then
    same "$answer" "$(<"$repo.clipboard")"
  fi
}

# This is not <Esc>, because feedkeys() makes vim wait for a key after it here.
function empty_question_starts_no_job() {
  local repo key end
  case_repo || return
  answers '  one'
  for key in aa ae; do
    for end in '\<CR>' '  \<CR>' 'make it\<C-c>'; do
      in_file "$repo" notes.txt "
        call Press(\"2GVj\\<Space>$key$end\")
        call Wait()
        call Save('after')
        call SavePopup('popup')" || return
      same "$text" "$(<"$repo.after")" && same '' "$(<"$repo.popup")" \
        && [[ ! -e $repo.args ]] || return
      if grep Claude "$repo.messages"; then
        return 1
      fi
    done
  done
}

# starts_no_job <repo> <message> <file> <selection> <lines of Vim script>
# Tells if both keys give only the message, after the lines ran.
function starts_no_job() {
  local key
  answers '  one'
  for key in ae aa; do
    in_file "$1" "$3" "
      $5
      call Save('before')
      call Try('said', '$4', '$key')
      call Save('after')" || return
    same "$2" "$(<"$1.said")" && same "$(<"$1.before")" "$(<"$1.after")" \
      && [[ ! -e $1.args ]] || return
  done
}

# starts_a_job <repo> <file> <selection>
function starts_a_job() {
  answers '  one'
  in_file "$1" "$2" "call Try('said', '$3', 'aa')" && [[ -e $1.args ]]
}

# Only the buffer has the name .env, because the sandbox of Claude Code refuses
# to read such a file. The link has a harmless name.
function secret_file_starts_no_job() {
  local repo
  case_repo && ln -s -- .env "$repo/link.txt" || return
  starts_no_job "$repo" "$secret" notes.txt 2GVj 'silent file .env' \
    && starts_no_job "$repo" "$secret" notes.txt 2GVj 'silent file link.txt'
}

# The selections touch the first line of the part, its text, and the end of it
# from below and from above. The other part and the message may go to Claude.
function secret_diff_starts_no_job() {
  local repo file keys all name newline=$'\n'
  case_repo || return
  for file in COMMIT_EDITMSG x.diff; do
    for all in "$message" "${message//$newline/$newline# }" \
      "${message//diff --git a\/.env b\//diff --cc }"; do
      print -r -- "$all" >"$repo/$file"
      for keys in 3GV 7GV 7GVj ggVjj 12GV7G; do
        starts_no_job "$repo" "$secret" "$file" "$keys" '' || return
      done
      for keys in ggVj 8GV 12GV; do
        starts_a_job "$repo" "$file" "$keys" || return
      done
    done
  done

  for name in '"a/b\tc" "b/b\tc"' 'b.txt b.txt'; do
    print -r -- "${message/a\/.env b\/.env/$name}" >"$repo/x.diff"
    starts_no_job "$repo" "$secret" x.diff 7GV '' || return
  done
}

# The status window of fugitive shows the diff of a file with no `diff --git`
# line. .env is only in the index, because the sandbox of Claude Code refuses to
# read such a file. The last selection also has lines with no secret. Try()
# presses <CR> after the key, which would open a file here.
function status_window_starts_no_job() {
  local repo blob keys
  local reason='The git status can show a secret file, so nothing goes to Claude'
  case_repo \
    && blob=$(print -r -- KEY=hunter2 | git -C "$repo" hash-object -w --stdin) \
    && git -C "$repo" update-index --add --cacheinfo "100644,$blob,.env" \
    || return
  for keys in V Vk ggV; do
    starts_no_job "$repo" "$reason" notes.txt "$keys" '
      Git
      call search("^A \\.env$")
      normal =
      nnoremap <buffer> <CR> <Nop>
      if &filetype !=# "fugitive" || !search("^+KEY=hunter2$")
        throw "The status window does not show the diff"
      endif' || return
  done
}

# The folder of the file decides, also for a new one. For a commit message and a
# buffer with no file, the current folder decides.
function switched_off_repo_starts_no_job() {
  local repo off
  case_repo && off=$repo && case_repo || return
  print -r -- $'[vim-ai]\n\tenabled = false' >>"$off/.git/config"
  print -r -- 'feat: x' >"$off.COMMIT_EDITMSG"
  cp -- "$off.COMMIT_EDITMSG" "$off/COMMIT_EDITMSG" || return
  starts_no_job "$repo" "$switched_off" "$off/notes.txt" 2GVj '' \
    && starts_no_job "$repo" "$switched_off" "$off/new/a/b.txt" V '' \
    && starts_a_job "$off" "$repo/notes.txt" 2GVj \
    && starts_a_job "$repo" "$off/COMMIT_EDITMSG" V || return
  print -r -- 'feat: x' >"$repo/COMMIT_EDITMSG"
  starts_no_job "$off" "$switched_off" "$repo/COMMIT_EDITMSG" V '' \
    && starts_no_job "$off" "$switched_off" "$repo/notes.txt" V enew || return
  other_ways_to_a_switched_off_repo "$repo" "$off"
}

# other_ways_to_a_switched_off_repo <repo> <switched-off repo>
# The text is from the second repo, but neither its path nor the current folder
# tells so. fugitive writes the output of git to a temporary folder, where <CR>
# would open a commit. git gives GIT_DIR to the editor in a linked worktree.
function other_ways_to_a_switched_off_repo() {
  local view
  for view in 'Git log --oneline' 'Git show HEAD' 'Git blame'; do
    starts_no_job "$2" "$switched_off" a.txt V "
      $view
      if expand('%:p') =~# '^$2' || getline(1) ==# 'one'
        throw 'This is not the output of git'
      endif
      nnoremap <buffer> <CR> <Nop>" || return
  done
  ln -s -- "$2/notes.txt" "$1/link.txt" || return
  starts_no_job "$1" "$switched_off" link.txt V '' \
    && GIT_DIR=$1/.git \
      starts_no_job "$1" "$switched_off" "$2/notes.txt" V ''
}

# leaves_the_lines <repo> <message>
# Tells if the text stays, no popup opens, and the message says why.
function leaves_the_lines() {
  in_file "$1" notes.txt '
    call Press("2GVj\<Space>aemake it short\<CR>")
    call Wait()
    call Save("after")
    call SavePopup("popup")' || return
  same "$text" "$(<"$1.after")" && same '' "$(<"$1.popup")" \
    && grep -qxF -- "$2" "$1.messages"
}

# The last two are not failures of Claude: the second press of the key stops the
# job, and a buffer can refuse a change.
function failure_leaves_the_lines() {
  local repo
  case_repo || return
  answers '  one'
  FAKE_CODE=1 leaves_the_lines "$repo" 'Claude: ended with exit code 1' \
    && FAKE_OUT='  one' \
      leaves_the_lines "$repo" 'Claude: the answer is not JSON' \
    && FAKE_OUT='{"is_error": true, "result": "Not logged in"}' \
      leaves_the_lines "$repo" 'Claude: Not logged in' \
    && FAKE_OUT='{"result": "```\n\n```"}' \
      leaves_the_lines "$repo" 'Claude: the answer is empty' || return

  FAKE_WAIT=0.2 in_file "$repo" notes.txt '
    call Press("2GVj\<Space>aemake it short\<CR>")
    call Try("said", "2GV", "ae")
    sleep 400m
    call Save("after")' || return
  same 'Claude is stopped' "$(<"$repo.said")" \
    && same "$text" "$(<"$repo.after")" || return

  in_file "$repo" notes.txt '
    setlocal nomodifiable
    call Try("said", "2GV", "ae")' || return
  same 'This buffer cannot be changed' "$(<"$repo.said")" \
    && [[ ! -e $repo.args ]]
}

check 'a rewrite replaces only the selected lines' rewrite_replaces_the_lines
check 'Claude gets only the lines, the type and the request' \
  claude_gets_only_the_lines
check 'one undo brings the lines back' one_undo_brings_them_back
check 'lines that changed are not replaced' changed_lines_are_not_replaced
check 'an answer opens a popup' answer_opens_a_popup
check 'the popup moves, copies and closes' popup_moves_copies_closes
check 'an empty question starts no job' empty_question_starts_no_job
check 'a secret file starts no job' secret_file_starts_no_job
check 'the diff of a secret file starts no job' secret_diff_starts_no_job
check 'the git status window starts no job' status_window_starts_no_job
check 'a switched-off repo starts no job' switched_off_repo_starts_no_job
check 'a failure leaves the lines' failure_leaves_the_lines
