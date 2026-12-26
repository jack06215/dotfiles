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
  " One append(), so that one `u` takes it out.
  call append(0, empty(getline(1)) ? l:text : l:text + [''])
  call cursor(1, 1)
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
  if l:modified || s:modified || !s:has_message()
    call s:store(a:buffer, s:lines, s:comment)
    cquit
  endif
endfunction

function! s:has_message() abort
  if s:last_line(s:lines, s:comment) == 0
    return s:has_text_below_comment()
  endif
  return !empty(s:message(s:lines, s:comment))
endfunction

" The message part, with no empty lines at its end. The list is empty when the
" part has no text, or is only a type prefix.
function! s:message(lines, comment) abort
  let l:last = s:last_line(a:lines, a:comment)
  while l:last > 0 && a:lines[l:last - 1] !~# '\S'
    let l:last -= 1
  endwhile
  let l:message = slice(a:lines, 0, l:last)
  let l:text = filter(copy(l:message), 'v:val =~# "\\S"')
  return len(l:text) == 1 && commitmsg#is_prefix(l:text[0]) ? [] : l:message
endfunction

" The message of a squash starts with a comment line, and the texts of the
" commits are below it. The diff below the scissors line is not a text.
function! s:has_text_below_comment() abort
  let l:scissors = match(s:lines, '^. -\{24,} >8 -\{24,}$')
  let l:lines = l:scissors < 0 ? s:lines : s:lines[: l:scissors]
  let l:IsText = {_, line -> line =~# '\S' && line[0] !=# s:comment}
  return indexof(l:lines, l:IsText) >= 0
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
