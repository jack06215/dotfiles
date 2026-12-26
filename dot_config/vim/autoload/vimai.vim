" vim: set ft=vim :
" What may go to Claude: not the text of a file that can hold a secret, and
" nothing from a repo where the user turned the AI off.

" The Read(...) rules under permissions.deny in
" dot_config/claude/settings.json.tmpl, which keep Claude Code from the same
" files. tools/vim-test/test_ai_secrets.zsh compares the two lists.
let s:secret_patterns = [
      \ '**/*.key',
      \ '**/*.pem',
      \ '**/*.tfvars*',
      \ '**/*.token',
      \ '**/.env*',
      \ '**/.ssh/**',
      \ '**/credentials.json',
      \ '**/id_ecdsa*',
      \ '**/id_ed25519*',
      \ '**/id_rsa*',
      \ '**/secrets/**',
      \ '**/token',
      \ '**/token.json',
      \ '~/.aws/credentials',
      \ '~/.config/gh/hosts.yml',
      \ '~/.docker/config.json',
      \ '~/.git-credentials',
      \ '~/.gnupg/**',
      \ '~/.kube/config',
      \ '~/.netrc',
      \ '~/.ssh/**',
      \ ]

" What chezmoi adds to the name of a file or a folder in its source tree.
let s:chezmoi_prefixes = '\c^\%(\%(encrypted\|private\|readonly\|empty'
      \ .. '\|executable\|create\|modify\|remove\|exact\|external\|symlink'
      \ .. '\|literal\|run\|once\|onchange\|before\|after\)_\)\+'
let s:chezmoi_suffixes = '\c\%(\.tmpl\|\.literal\|\.age\|\.asc\)\+$'

" The lines of a diff that have a name, and what is before the name there.
let s:name_prefixes = {
      \ '--- ': 'a/',
      \ '+++ ': 'b/',
      \ 'rename from ': '',
      \ 'rename to ': '',
      \ 'copy from ': '',
      \ 'copy to ': '',
      \ }

function! vimai#secret_patterns() abort
  return copy(s:secret_patterns)
endfunction

" If the path matches one of the patterns, as it is or as the target of a
" chezmoi source file.
function! vimai#is_secret(path) abort
  return a:path =~# s:secret_regex
        \ || s:chezmoi_target(a:path) =~# s:secret_regex
endfunction

" The lines of a git diff that may go to Claude. One line replaces the part of a
" file that can hold a secret, and of a file whose name is not clear.
function! vimai#safe_diff(lines) abort
  let l:safe = []
  let l:start = s:next_part(a:lines, 0)
  while l:start >= 0
    let l:next = s:next_part(a:lines, l:start + 1)
    let l:part = a:lines[l:start : (l:next < 0 ? -1 : l:next - 1)]
    let l:names = s:part_names(l:part)
    let l:secrets = filter(copy(l:names), {_, name -> vimai#is_secret(name)})
    if empty(l:names)
      call add(l:safe, '[a file whose name vim cannot read: left out]')
    elseif !empty(l:secrets)
      call add(l:safe, '[' .. l:secrets[0]
            \ .. ': left out, because it can hold a secret]')
    else
      call extend(l:safe, l:part)
    endif
    let l:start = l:next
  endwhile
  return l:safe
endfunction

" If the AI is on in the repo of the folder. git ends with 1 when there is no
" value. With each other error, the AI is off, because a value that git cannot
" read can be a wish to turn it off.
function! vimai#is_enabled(folder) abort
  let l:output = systemlist('git -C ' .. shellescape(a:folder)
        \ .. ' config --type=bool --get vim-ai.enabled')
  " A warning of the shell or of git comes before the value.
  return v:shell_error ? v:shell_error == 1 : get(l:output, -1, '') ==# 'true'
endfunction

" One regular expression for all patterns. It also matches a path below a file
" or folder that matches. `~/` matches at any depth, because a diff has only
" paths inside the repo. Upper and lower case are the same, as on the disk of
" macOS.
function! s:build_secret_regex() abort
  let l:branches = []
  for l:pattern in s:secret_patterns
    let l:name = substitute(l:pattern, '^\%(\*\*\|\~\)/', '', '')
    let l:below = l:name =~# '/\*\*$'
    let l:name = escape(substitute(l:name, '/\*\*$', '', ''), '\.*[]^$~')
    let l:name = substitute(l:name, '\\\*', '[^/]*', 'g')
    call add(l:branches, l:name .. (l:below ? '/.' : '\%(/\|$\)'))
  endfor
  return '\c\%(^\|/\)\%(' .. join(l:branches, '\|') .. '\)'
endfunction

let s:secret_regex = s:build_secret_regex()

function! s:chezmoi_target(path) abort
  return split(a:path, '/', 1)
        \ ->map({_, name -> name->substitute(s:chezmoi_prefixes, '', '')
        \   ->substitute('\c^dot_', '.', '')
        \   ->substitute(s:chezmoi_suffixes, '', '')})
        \ ->join('/')
endfunction

" The index of the first line of the next part of a diff, or -1.
function! s:next_part(lines, start) abort
  return match(a:lines, '\C^diff --\%(git\|cc\|combined\) ', a:start)
endfunction

" The old and the new name of the file of one part of a diff. The list is empty
" when a name is not clear: git put it in double quotes, or the prefixes are not
" a/ and b/.
function! s:part_names(part) abort
  let l:names = []
  " Below the first @@, a line that looks like a name is text of the file.
  let l:hunk = match(a:part, '^@@')
  for l:line in a:part[1 : (l:hunk < 0 ? -1 : l:hunk - 1)]
    let l:key = matchstr(l:line,
          \ '\C^\%(---\|+++\|\%(rename\|copy\) \%(from\|to\)\) ')
    " git puts a tab after a name with a space.
    let l:name = substitute(strpart(l:line, len(l:key)), '\t$', '', '')
    if empty(l:key) || l:name ==# '/dev/null'
      continue
    endif
    let l:prefix = s:name_prefixes[l:key]
    if l:name[0] ==# '"' || stridx(l:name, l:prefix) != 0
      return []
    endif
    call add(l:names, strpart(l:name, len(l:prefix)))
  endfor

  let l:header = matchstr(a:part[0], '\C^diff --\%(cc\|combined\) \zs.*')
  if !empty(l:header)
    return l:header[0] ==# '"' ? [] : [l:header] + l:names
  endif
  let l:header = matchstr(a:part[0], '\C^diff --git \zs.*')
  if empty(l:names)
    " Both names are the same here, so each one is half of `a/<name> b/<name>`.
    let l:names = [strpart(l:header, 2, (len(l:header) - 5) / 2)]
  endif
  " With no prefixes, a name in a folder a or b looks as if it had one. The
  " first line tells the difference.
  return l:header ==# 'a/' .. l:names[0] .. ' b/' .. l:names[-1] ? l:names : []
endfunction
