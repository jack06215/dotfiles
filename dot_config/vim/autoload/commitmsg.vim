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

" The number of the last line of the message part, or 0 when line 1 is a
" comment.
function! commitmsg#last_line() abort
  return s:last_line(getline(1, '$'), &commentstring[0])
endfunction

function! commitmsg#is_prefix(text) abort
  return a:text =~# '^\w\+\%((.*)\)\?!\?:\s*$'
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

function! s:last_line(lines, comment) abort
  let l:first = indexof(a:lines, {_, line -> line[0] ==# a:comment})
  return l:first < 0 ? len(a:lines) : l:first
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
    let s:comment = getbufvar(a:buffer, '&commentstring')[0]
    let s:modified = getbufvar(a:buffer, '&modified')
  endif
endfunction

function! s:on_leave(buffer) abort
  " `:cq` and a signal already end vim with an error.
  if s:saved || v:exiting
    return
  endif
  " With 'confirm', the answer No to "Save changes?" resets 'modified' between
  " QuitPre and this event.
  let l:modified = s:modified
  call s:remember(a:buffer)
  if l:modified || s:modified || !s:has_message()
    cquit
  endif
endfunction

function! s:has_message() abort
  let l:last = s:last_line(s:lines, s:comment)
  if l:last == 0
    return s:has_text_below_comment()
  endif
  let l:text = filter(s:lines[: l:last - 1], 'v:val =~# "\\S"')
  return len(l:text) > 1
        \ || (len(l:text) == 1 && !commitmsg#is_prefix(l:text[0]))
endfunction

" The message of a squash starts with a comment line, and the texts of the
" commits are below it. The diff below the scissors line is not a text.
function! s:has_text_below_comment() abort
  let l:scissors = match(s:lines, '^. -\{24,} >8 -\{24,}$')
  let l:lines = l:scissors < 0 ? s:lines : s:lines[: l:scissors]
  let l:IsText = {_, line -> line =~# '\S' && line[0] !=# s:comment}
  return indexof(l:lines, l:IsText) >= 0
endfunction
