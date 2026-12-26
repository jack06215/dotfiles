" vim: set ft=vim :
" The logic of the commit message buffer. after/ftplugin/gitcommit.vim calls it,
" so vim reads this file only for a commit message.
"
" The message part is each line above the first comment line. A type prefix is a
" line such as `feat(x): `, with no text after the colon.

" The file that vim was started for: its path, whether the user saved it, and
" what its buffer had when the user last asked vim to quit.
let s:file = ''
let s:saved = v:false
let s:lines = []
let s:comment = '#'
let s:modified = v:false

" The types of _GIT_COMMIT_TYPES in dot_config/zsh/src/git.zsh, which `gcm`
" offers. Keep the two lists the same.
let s:types = ['feat', 'fix', 'docs', 'style', 'refactor', 'perf', 'test',
      \ 'build', 'ci', 'chore', 'revert']

" The line that commit.verbose puts above the diff. git takes nothing from this
" line on.
let s:scissors = '^. -\{24,} >8 -\{24,}$'

" The number of the last line of the message part, or 0 when line 1 is a
" comment.
function! commitmsg#last_line() abort
  let l:comment = &commentstring[0]
  let l:first = indexof(getline(1, '$'), {_, line -> line[0] ==# l:comment})
  return l:first < 0 ? line('$') : l:first
endfunction

function! commitmsg#is_prefix(text) abort
  return a:text =~# '^\w\+\%((.*)\)\?!\?:\s*$'
endfunction

" The text that git takes from the buffer. The list is empty when there is no
" text, or only a type prefix.
function! commitmsg#message(buffer) abort
  return s:message(getbufline(a:buffer, 1, '$'), s:comment_of(a:buffer))
endfunction

" The lines above the scissors line, or all lines when there is none.
function! commitmsg#above_diff(buffer) abort
  let l:lines = getbufline(a:buffer, 1, '$')
  let l:scissors = match(l:lines, s:scissors)
  return l:scissors < 0 ? l:lines : slice(l:lines, 0, l:scissors)
endfunction

" Put the lines in the place of all text above the scissors line, and keep the
" comments. The text is not only the message part, because in the message of a
" squash, git would commit the texts between the comments too.
function! commitmsg#replace(buffer, lines) abort
  let l:old = commitmsg#above_diff(a:buffer)
  let l:comment = s:comment_of(a:buffer)
  let l:new = a:lines + ['']
        \ + filter(copy(l:old), {_, line -> line[0] ==# l:comment})
  call s:start_undo_step(a:buffer)
  call appendbufline(a:buffer, 0, l:new)
  if !empty(l:old)
    call deletebufline(a:buffer, len(l:new) + 1, len(l:new) + len(l:old))
  endif
  call s:go_to_start(a:buffer)
endfunction

" Put the lines above line 1, and delete nothing. In insert mode, the cursor
" stays in the text that the user types.
function! commitmsg#insert(buffer, lines) abort
  let l:is_free = empty(get(getbufline(a:buffer, 1), 0, ''))
  call s:start_undo_step(a:buffer)
  call appendbufline(a:buffer, 0, l:is_free ? a:lines : a:lines + [''])
  if !s:is_typing()
    call s:go_to_start(a:buffer)
  endif
endfunction

" git removes the space at the end of `feat(x): ` before it opens the editor.
function! commitmsg#restore_space() abort
  let l:line = getline(1)
  if !commitmsg#is_prefix(l:line) || l:line =~# '\s$'
        \ || !&modifiable || &readonly
    return
  endif
  " The space alone is not a change of the user. But the ftplugin can run again
  " in a buffer that has unsaved changes, and those must still count.
  let l:modified = &modified
  call setline(1, l:line .. ' ')
  let &l:modified = l:modified
endfunction

" git makes the commit when the editor ends with 0, also after `:q!`. So end vim
" with an error when the user leaves without a save, and there is no message or
" there are unsaved changes. This holds only when vim was started for this file,
" because `:Git commit` opens the buffer in a vim that has other work.
function! commitmsg#cancel_without_save() abort
  let l:file = s:full_path(bufname('%'))
  if argc() != 1 || s:full_path(argv(0)) !=# l:file
    return
  endif
  let s:file = l:file
  let l:buffer = bufnr('%')
  augroup commitmsg_cancel
    autocmd!
    autocmd BufWritePost <buffer> call s:on_write(expand('<afile>'))
    execute 'autocmd QuitPre * call s:remember(' .. l:buffer .. ')'
    execute 'autocmd VimLeavePre * call s:on_leave(' .. l:buffer .. ')'
  augroup END
endfunction

" Keep the text of each save, so that commitmsg#restore() finds it when a hook
" refuses the commit. s:on_leave() keeps the text of a cancelled commit.
function! commitmsg#store_on_save() abort
  augroup commitmsg_store
    autocmd! * <buffer>
    autocmd BufWritePost <buffer>
          \ call s:store(bufnr('%'), getline(1, '$'), &commentstring[0])
  augroup END
endfunction

" Put the last commit text of the repo above line 1.
function! commitmsg#restore() abort
  let l:file = s:text_file(bufnr('%'))
  let l:text = filereadable(l:file) ? readfile(l:file) : []
  if empty(l:text)
    echo 'No earlier commit text'
    return
  endif
  call commitmsg#insert(bufnr('%'), l:text)
endfunction

" The keys for Tab in insert mode. On line 1, it opens the list of the types or
" of the scopes. In all other places, it does the same as the mapping in vimrc.
function! commitmsg#tab() abort
  if pumvisible()
    return "\<C-n>"
  endif
  let l:before = strpart(getline('.'), 0, col('.') - 1)
  if line('.') == 1 && l:before =~# '^\w*$'
    let l:start = 0
    let l:words = s:types
  elseif line('.') == 1 && l:before =~# '^\w\+([^)]*$'
    let l:start = stridx(l:before, '(') + 1
    let l:words = s:scopes()
  else
    return "\<Tab>"
  endif
  let l:typed = strpart(l:before, l:start)
  let l:found = filter(copy(l:words), {_, word -> stridx(word, l:typed) == 0})
  if empty(l:found)
    return "\<Tab>"
  endif
  call complete(l:start + 1, l:found)
  return ''
endfunction

function! s:comment_of(buffer) abort
  return getbufvar(a:buffer, '&commentstring')[0]
endfunction

" Make the next change of the buffer an undo step of its own, and not a part of
" what the user typed last. vim starts a new step when 'undolevels' is set, also
" to the same value. The global value does this only for the current buffer, so
" set the local one.
function! s:start_undo_step(buffer) abort
  call setbufvar(a:buffer, '&undolevels', getbufvar(a:buffer, '&l:undolevels'))
endfunction

" Put the cursor at the start of line 1. In insert mode, it goes to the end, so
" that the next keys do not land in front of the type.
function! s:go_to_start(buffer) abort
  if a:buffer == bufnr('%')
    call cursor(1, s:is_typing() ? col([1, '$']) : 1)
  endif
endfunction

function! s:is_typing() abort
  return mode() =~# '^[iR]'
endfunction

function! s:full_path(file) abort
  return resolve(fnamemodify(a:file, ':p'))
endfunction

" `:w other` also comes here, but git does not read that file.
function! s:on_write(file) abort
  if s:full_path(a:file) ==# s:file
    let s:saved = v:true
  endif
endfunction

" `:q!` unloads the buffer when another window is open. Then the values of the
" last time stay.
function! s:remember(buffer) abort
  if bufloaded(a:buffer)
    let s:lines = getbufline(a:buffer, 1, '$')
    let s:comment = s:comment_of(a:buffer)
    let s:modified = getbufvar(a:buffer, '&modified')
  endif
endfunction

function! s:on_leave(buffer) abort
  " `:cq` and a signal already end vim with an error. After a signal, the buffer
  " is already closed, and its text is only in the swap file.
  if v:exiting
    call s:remember(a:buffer)
    call s:store(a:buffer, s:lines, s:comment)
    return
  endif
  if s:saved
    return
  endif
  " With 'confirm', the answer No to "Save changes?" resets 'modified' between
  " QuitPre and this event.
  let l:modified = s:modified
  call s:remember(a:buffer)
  if l:modified || s:modified || empty(s:message(s:lines, s:comment))
    call s:store(a:buffer, s:lines, s:comment)
    cquit
  endif
endfunction

" The text that git takes from the buffer: no comment lines, nothing from the
" scissors line on, and no needless empty lines. The list is empty when there is
" no text, or only a type prefix. This is not the message part, because in the
" message of a squash, the texts of the commits are between comments.
function! s:message(lines, comment) abort
  let l:message = []
  let l:gap = v:false
  for l:line in a:lines
    if l:line =~# s:scissors
      break
    elseif l:line !~# '\S'
      let l:gap = !empty(l:message)
    elseif l:line[0] !=# a:comment
      call extend(l:message, l:gap ? ['', l:line] : [l:line])
      let l:gap = v:false
    endif
  endfor
  let l:only_prefix = len(l:message) == 1 && commitmsg#is_prefix(l:message[0])
  return l:only_prefix ? [] : l:message
endfunction

" An error here must not stop s:on_leave(), because git makes the commit when
" that function does not reach `cquit`.
function! s:store(buffer, lines, comment) abort
  let l:message = s:message(a:lines, a:comment)
  if empty(l:message)
    return
  endif
  try
    let l:file = s:text_file(a:buffer)
    if empty(l:file)
      return
    endif
    " A text can be private.
    call mkdir(fnamemodify(l:file, ':h'), 'p', 0700)
    call writefile(l:message, l:file)
    call setfperm(l:file, 'rw-------')
  catch
    echohl WarningMsg
    echomsg 'The commit text is not stored:' v:exception
    echohl None
  endtry
endfunction

" The file with the last commit text of the repo, or '' when there is no repo.
function! s:text_file(buffer) abort
  let l:git_dir = s:git_dir(a:buffer)
  if empty(l:git_dir)
    return ''
  endif
  let l:state = empty($XDG_STATE_HOME) ? '~/.local/state' : $XDG_STATE_HOME
  return expand(l:state) .. '/vim/commit/' .. sha256(l:git_dir) .. '.txt'
endfunction

" git opens a file in its own folder. The file of `gcm` is in a temporary
" folder, and there vim runs in the repo.
function! s:git_dir(buffer) abort
  let l:folder = fnamemodify(bufname(a:buffer), ':p:h')
  if filereadable(l:folder .. '/HEAD')
    return resolve(l:folder)
  endif
  let l:output = systemlist('git rev-parse --absolute-git-dir')
  " A warning of the shell or of git comes before the path.
  return v:shell_error ? '' : resolve(get(l:output, -1, ''))
endfunction

" The scopes of the last commits. The most used one is first, and for the same
" count, the one that was used last. There are none when git fails.
function! s:scopes() abort
  if exists('b:commitmsg_scopes')
    return b:commitmsg_scopes
  endif
  let l:subjects = systemlist('git log -500 --format=%s')
  let l:counts = {}
  let l:scopes = []
  for l:subject in v:shell_error ? [] : l:subjects
    let l:scope = matchstr(l:subject, '^\w\+(\zs[^)]\+\ze)!\?:')
    if empty(l:scope)
      continue
    endif
    if !has_key(l:counts, l:scope)
      let l:counts[l:scope] = 0
      call add(l:scopes, l:scope)
    endif
    let l:counts[l:scope] += 1
  endfor
  " git prints the last commit first, and sort() keeps the order of equal items.
  let b:commitmsg_scopes =
        \ sort(l:scopes, {a, b -> l:counts[b] - l:counts[a]})
  return b:commitmsg_scopes
endfunction
