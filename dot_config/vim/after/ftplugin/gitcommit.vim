" vim: set ft=vim :
" Additions on top of vim's bundled gitcommit ftplugin, which already covers
" textwidth=72, formatoptions+=tl and nomodeline.
"
" The buffer comes from one of these:
" - `gcm` in git.zsh: line 1 pre-filled as `type(scope): `, then a `# :wq! to
"   commit` / `# :cq! to discard commit` banner and the staged diff, every line
"   comment-prefixed.
" - `git commit` and lazygit: the message, git's comments, and then the diff
"   below the scissors line. That diff is not comment-prefixed.
"
" The logic is in autoload/commitmsg.vim, and that of the draft in
" autoload/vimai.vim.

" 51 marks the 50-char subject limit, 73 the 72-char body wrap.
setlocal colorcolumn=51,73
setlocal spell spelllang=en_us
" The default wants a capital letter at the start of a sentence, which marks the
" `feat` of each subject as an error.
setlocal spellcapcheck=
" The diff block below the banner is dense enough without listchars on it.
setlocal nolist
" Throwaway buffers in a mktemp dir - no reason to accrue undo history.
setlocal noundofile
" No completion popup while writing prose. This is the buffer variable that
" asyncomplete#disable_for_buffer() sets; assigning it directly avoids an
" exists('*...') guard on an autoload function, which can never be true until
" something has already called into that autoload file.
let b:asyncomplete_enable = 0

" The last commit text, also of a commit that was cancelled or that a hook
" refused.
nnoremap <buffer> <leader>gm <Cmd>call commitmsg#restore()<CR>
" A draft from Claude for the staged diff.
if get(g:, 'vimai_available', 0)
  nnoremap <buffer> <leader>ac <Cmd>call vimai#draft()<CR>
endif
" The types and the scopes on line 1. This is not an <expr> mapping, because vim
" does not let one call complete().
inoremap <buffer> <silent> <Tab> <C-r>=commitmsg#tab()<CR>

call commitmsg#store_on_save()
call commitmsg#cancel_without_save()
" Before the cursor goes to the end of line 1, so that it lands after the space.
call commitmsg#restore_space()

" Land at the end of gcm's prefix and start typing. Guarded on the trailing
" colon so a plain `git commit` (empty line 1) still opens in normal mode at
" the top, and on argc() so opening a commit message inside an existing
" session doesn't yank you into insert.
if getline(1) =~# ':\s*$'
  call cursor(1, col([1, '$']))
  if argc() <= 1
    autocmd VimEnter <buffer> ++once startinsert!
  endif
endif
