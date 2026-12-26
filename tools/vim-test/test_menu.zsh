#!/usr/bin/env zsh
# Tests the menu of the leader keys, which Space opens.
# tools/vim-test/run.zsh sources this file.
#
#   zsh tools/vim-test/run.zsh menu

print -r -- $'one\ntwo\nthree' >"$scratch/text.txt"

# The menu waits for a key, and vim runs timers during that wait. So a timer
# presses the keys and looks at the result.
cat >"$scratch/press.vim" <<'EOF'
let g:menus = []
let g:selected = ''
let s:keys = split($MENU_KEYS, '\zs')

" The lines of the open menu, or an empty list.
function! Menu() abort
  for l:id in popup_list()
    if popup_getpos(l:id).visible
          \ && getbufvar(winbufnr(l:id), '&filetype') ==# 'which_key'
      return getbufline(winbufnr(l:id), 1, '$')
    endif
  endfor
  return []
endfunction

" If menu number a:index has the text. The first menu is 0.
function! Has(index, text) abort
  return stridx(join(get(g:menus, a:index, []), "\n"), a:text) >= 0
endfunction

function! Name(keys) abort
  return g:vimrc_leader_names[a:keys]
endfunction

" The text of register q, after the end of a recording into it.
function! Recorded() abort
  if !empty(reg_recording())
    call feedkeys('q', 't')
  endif
  return @q
endfunction

function! s:Step(timer) abort
  let l:menu = Menu()
  if !empty(l:menu) && l:menu !=# get(g:menus, -1, [])
    call add(g:menus, l:menu)
    call writefile(l:menu, $SEEN, 'a')
    if !empty(s:keys)
      call feedkeys(remove(s:keys, 0), 't')
    endif
  endif
  if eval($UNTIL)
    qa!
  endif
endfunction

" <leader>mp in visual mode, but it only tells what is selected.
xnoremap <leader>mp <Cmd>let g:selected = mode() .. line('v') .. line('.')<CR>

call timer_start(50, function('s:Step'), {'repeat': -1})
call feedkeys(eval('"' .. $FIRST_KEYS .. '"'), 't')
EOF

# press <first keys> <menu keys> <condition>
# Opens a text file in vim and types the first keys. In each menu that opens, it
# then types one of the menu keys. It is successful when the condition, a Vim
# expression, becomes true. If that does not occur, vim ends with an error when
# its input ends, and the text of the menus is printed.
function press() {
  : >"$scratch/seen"
  # zsh does not wait for the end of the sleep.
  if ! FIRST_KEYS=$1 MENU_KEYS=$2 UNTIL=$3 SEEN=$scratch/seen \
    vim --not-a-term -S "$scratch/press.vim" "$scratch/text.txt" \
    < <(sleep 10) >/dev/null 2>"$scratch/vim.err"; then
    print -r -- 'The menus were:'
    cat -- "$scratch/seen"
    return 1
  fi
}

# runs_a_window_key
# Also with a count and in a recording, which must have the keys only once.
function runs_a_window_key() {
  press '\<Space>' wv "winnr('$') == 2 && empty(Menu())" || return
  press 'qq20\<Space>' wv "winwidth(0) == 20 && Recorded() ==# '20 wv'"
}

cat >"$scratch/fast.vim" <<'EOF'
call feedkeys("\<Space>wv", 'x')
let s:split = winnr('$')
call feedkeys("\<Space>wd", 'x')
let s:closed = winnr('$')
" The function exists only after the first menu, because it is autoload code.
if s:split == 2 && s:closed == 1 && empty(popup_list())
      \ && !exists('*which_key#start')
  qa!
endif
cquit!
EOF

cat >"$scratch/names.vim" <<'EOF'
doautocmd User lsp_buffer_enabled
let s:keys = maplist()
      \ ->filter({_, map -> map.mode =~# '[nvx ]' && map.lhsraw =~# '^ .'})
      \ ->map({_, map -> map.lhsraw[1:]})
let s:names = get(g:, 'vimrc_leader_names', {})
call writefile(s:keys, $SEEN .. '.keys')
call writefile(filter(copy(s:keys), {_, keys -> keys !=# 'w'
      \ && empty(get(s:names, keys, ''))}), $SEEN .. '.unnamed')
qa!
EOF

# each_key_has_a_name
# The keys cr and ca are only in a buffer with a language server, and gm only in
# a commit message. So they tell if the list has the keys of those buffers.
function each_key_has_a_name() {
  local key
  local -a keys unnamed
  print -r -- 'feat: x' >"$scratch/COMMIT_EDITMSG"
  SEEN=$scratch/names \
    run_vim "$scratch/names.vim" "$scratch/COMMIT_EDITMSG" || return
  keys=("${(@f)$(<"$scratch/names.keys")}")
  for key in ff cr ca gm; do
    if ((!${keys[(Ie)$key]})); then
      print -r -- "The list of the keys does not have: $key"
      return 1
    fi
  done
  unnamed=("${(@f)$(<"$scratch/names.unnamed")}")
  if [[ -n ${unnamed[1]} ]]; then
    print -r -- "Keys with no name: ${unnamed[*]}"
    return 1
  fi
}

cat >"$scratch/bare.vim" <<'EOF'
call writefile([maparg('<Space>', 'n'), maparg('<Space>', 'x')], $SEEN)
call writefile(split(execute('messages'), "\n"), $SEEN .. '.messages')
qa!
EOF

# no_plugin_no_menu
# Starts vim with all the plugins of this machine but vim-which-key.
function no_plugin_no_menu() {
  local plugin
  local real=${XDG_DATA_HOME:-$HOME/.local/share}/vim/plugged
  local data=$scratch/data
  mkdir -p -- "$data/vim/plugged" || return
  for plugin in "$real"/*(N-/); do
    [[ ${plugin:t} == vim-which-key ]] && continue
    ln -s -- "$plugin" "$data/vim/plugged/${plugin:t}" || return
  done
  XDG_DATA_HOME=$data SEEN=$scratch/bare \
    run_vim "$scratch/bare.vim" "$scratch/text.txt" || return
  if grep -E 'E[0-9]+:' "$scratch/bare.messages"; then
    return 1
  fi
  [[ "$(<"$scratch/bare")" == '<Nop>' ]]
}

check 'Space opens a menu with the groups' press '\<Space>' '' \
  "Has(0, '+File/Find') && Has(0, '+Git') && Has(0, '+Windows') \
&& !Has(0, '+Code')"
check 'a group shows its keys' press '\<Space>' f \
  "Has(1, Name('ff')) && Has(1, Name('fg')) && Has(1, Name('fb'))"
check 'the menu runs a window key' runs_a_window_key
# The count must not lose the selection.
check 'Space works in visual mode' press 'Vj3\<Space>' mp \
  "Has(0, Name('y')) && !Has(0, '+Git') && g:selected ==# 'V12'"
check 'fast keys work as before' \
  run_vim "$scratch/fast.vim" "$scratch/text.txt"
check 'each leader key has a name' each_key_has_a_name
check 'no plugin gives no menu and no error' no_plugin_no_menu
