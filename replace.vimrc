scriptencoding utf-8

let s:replace_height = 6
let s:find_label = 'Find:    '
let s:replace_label = 'Replace: '

function! s:OpenReplace() abort
  if exists('b:vim_config_replace')
    call s:CloseReplace()
    return
  endif
  if &buftype !=# '' || !&modifiable
    echo 'Find and replace needs a modifiable buffer'
    return
  endif

  let l:target = win_getid()
  let l:buffer = bufnr('%')
  let l:panel_buffer = get(w:, 'vim_config_replace_panel', 0)
  let l:panel = l:panel_buffer > 0 ? bufwinid(l:panel_buffer) : -1
  if l:panel != -1
    if get(getbufvar(winbufnr(l:panel), 'vim_config_replace', {}), 'buffer', -1) == l:buffer
      call win_gotoid(l:panel)
      return
    endif
    call win_execute(l:panel, 'close')
  endif

  let l:find = join(split(@/, "\n", 1), '\n')
  let l:literal_search = stridx(l:find, '\V') == 0 && stridx(strpart(l:find, 2), '\') < 0
  if l:literal_search
    let l:find = strpart(l:find, 2)
  endif
  " Vim search patterns can use a different magic level from new panel regexes.
  let l:regex = !l:literal_search && (l:find =~# '\m[\\^$]' || (&magic && l:find =~# '\m[.~*[]'))
  let l:case = !empty(l:find) && (!&ignorecase || (&smartcase && l:find =~# '\m\u'))
  execute 'botright ' . s:replace_height . 'new'
  setlocal buftype=nofile bufhidden=wipe nobuflisted noswapfile
  setlocal winfixheight nonumber norelativenumber signcolumn=no foldcolumn=0 nowrap
  setlocal nospell noautoindent nosmartindent nocindent
  let b:autopairs_enabled = 0
  let b:coc_enabled = 0
  let b:auto_save = 0
  let b:vim_config_replace = {
        \ 'target': l:target, 'buffer': l:buffer, 'regex': l:regex, 'case': l:case,
        \ 'regex_magic': l:regex ? (&magic ? '\m' : '\M') : '\v',
        \ 'pattern': '', 'tick': -1, 'matches': [], 'index': -1, 'highlights': [],
        \ }
  call setwinvar(l:target, 'vim_config_replace_panel', bufnr('%'))
  let l:leader = get(g:, 'mapleader', '\')
  let l:leader = empty(l:leader) || l:leader ==# '\' ? '\' : keytrans(l:leader)
  call setline(1, [s:find_label . l:find, s:replace_label, '',
        \ 'Tab Field · Enter Next · Esc for actions · q Close',
        \ printf('N Prev · %sx Regex · %sc Case · %ss Replace · %sS All · %su Clear',
        \ l:leader, l:leader, l:leader, l:leader, l:leader), ''])
  call matchadd('Title', '^\%(Find\|Replace\):')

  nnoremap <silent> <buffer> <Tab> <Cmd>call <SID>NextField()<CR>
  inoremap <silent> <buffer> <Tab> <Cmd>call <SID>NextField()<CR>
  inoremap <silent> <buffer> <CR> <Cmd>call <SID>ReplaceAction('next')<CR>
  nnoremap <silent> <buffer> <Leader>u <Cmd>call <SID>ClearReplaceField()<CR>
  inoremap <expr> <buffer> <BS> line('.') <= 2 && col('.') <= strlen(s:find_label) + 1 ? '' : "\<BS>"
  nnoremap <silent> <buffer> q <Cmd>call <SID>CloseReplace()<CR>
  nnoremap <silent> <buffer> <Esc> <Cmd>call <SID>CloseReplace()<CR>
  nnoremap <silent> <buffer> <Leader>ra <Cmd>call <SID>CloseReplace()<CR>
  for [l:key, l:action] in [['<CR>', 'next'], ['N', 'previous'], ['<Leader>x', 'regex'],
        \ ['<Leader>c', 'case'], ['<Leader>s', 'one'], ['<Leader>S', 'all']]
    execute 'nnoremap <silent> <buffer> ' . l:key . ' <Cmd>call <SID>ReplaceAction(' . string(l:action) . ')<CR>'
  endfor

  augroup VimConfigReplacePanel
    autocmd! * <buffer>
    autocmd TextChanged,TextChangedI,TextChangedP <buffer> call <SID>ReplaceFieldsChanged()
    autocmd BufWipeout <buffer> call <SID>ClearReplaceHighlights(getbufvar(str2nr(expand('<abuf>')), 'vim_config_replace', {}))
  augroup END
  call s:ReplaceAction('refresh')
  call cursor(1, strlen(s:find_label) + 1)
  if empty(l:find)
    startinsert!
  endif
endfunction

function! s:CloseReplace() abort
  let l:form = b:vim_config_replace
  if winnr('$') > 1
    close
    call win_gotoid(l:form.target)
  elseif bufexists(l:form.buffer)
    execute 'buffer ' . l:form.buffer
  else
    enew
  endif
endfunction

function! s:NextField() abort
  let l:field = line('.') == 1 ? 2 : 1
  call cursor(l:field, strlen(getline(l:field)) + 1)
  startinsert!
endfunction

function! s:ClearReplaceField() abort
  if line('.') <= 2
    let l:label = line('.') == 1 ? s:find_label : s:replace_label
    call setline('.', l:label)
    startinsert!
  endif
endfunction

function! s:ReplaceStatus(message) abort
  let l:form = b:vim_config_replace
  let l:options = 'Literal'
  if l:form.regex
    let l:options = l:form.regex_magic ==# '\v' ? 'Regex (Vim very magic)' : 'Regex (Vim search syntax)'
  endif
  let l:options .= l:form.case ? ' · Match case' : ' · Ignore case'
  if l:form.regex
    let l:options .= ' · $1 captures   \n line break'
  endif
  if getline(3) !=# l:options
    call setline(3, l:options)
  endif
  if getline(s:replace_height) !=# a:message
    call setline(s:replace_height, a:message)
  endif
  let b:vim_config_replace_ui_tick = b:changedtick
endfunction

function! s:ReplaceFieldsChanged() abort
  if b:changedtick != get(b:, 'vim_config_replace_ui_tick', -1)
    call s:ReplaceAction('refresh')
  endif
endfunction

function! s:ClearReplaceHighlights(form) abort
  for l:id in get(a:form, 'highlights', [])
    silent! call matchdelete(l:id, a:form.target)
  endfor
  if has_key(a:form, 'highlights')
    let a:form.highlights = []
  endif
endfunction

function! s:ReplaceTargetEntered() abort
  let l:panel = get(w:, 'vim_config_replace_panel', 0)
  if l:panel > 0
    let l:form = getbufvar(l:panel, 'vim_config_replace', {})
    if !empty(l:form) && l:form.buffer != bufnr('%')
      call s:ClearReplaceHighlights(l:form)
    endif
  endif
endfunction

function! s:ReplaceAction(action) abort
  let l:form = b:vim_config_replace
  let l:action = a:action
  if index(['regex', 'case'], l:action) >= 0
    let l:form[l:action] = !l:form[l:action]
    let l:action = 'refresh'
  endif
  if winbufnr(l:form.target) != l:form.buffer
    call s:ClearReplaceHighlights(l:form)
    call s:ReplaceStatus('The original buffer is no longer open in its window')
    return
  endif
  if stridx(getline(1), s:find_label) != 0 || stridx(getline(2), s:replace_label) != 0
    call s:ClearReplaceHighlights(l:form)
    call s:ReplaceStatus('Keep the Find and Replace labels on the first two lines')
    return
  endif
  let l:find = strpart(getline(1), strlen(s:find_label))
  if empty(l:find)
    call s:ClearReplaceHighlights(l:form)
    let l:form.pattern = ''
    call s:ReplaceStatus('Enter text to find')
    return
  endif
  let l:pattern = (l:form.case ? '\C' : '\c')
        \ . (l:form.regex ? l:form.regex_magic . l:find : '\V' . escape(l:find, '\'))
  let l:replacement = strpart(getline(2), strlen(s:replace_label))
  try
    call win_execute(l:form.target, 'let l:status = ' . expand('<SID>')
          \ . 'UpdateReplaceTarget(l:form, l:pattern, l:replacement, l:action)')
    call s:ReplaceStatus(l:status)
  catch /^Vim\%((\a\+)\)\=:/
    call s:ClearReplaceHighlights(l:form)
    call s:ReplaceStatus(substitute(v:exception, '^Vim\%((\a\+)\)\=:', '', ''))
  endtry
endfunction

function! s:CollectReplaceMatch(scan) abort
  let l:start = [line('.'), col('.') - 1]
  let l:text = submatch(0, 1)
  let l:last = l:start[0] + len(l:text) - 1
  let l:end_column = strlen(l:text[-1]) + (l:last == l:start[0] ? l:start[1] : 0)
  call add(a:scan.matches, {'start': l:start, 'end': [l:last, l:end_column], 'text': l:text,
        \ 'groups': a:scan.regex ? map(range(0, 9), 'submatch(v:val, 1)') : []})
  return ''
endfunction

function! s:RescanReplaceMatches(form, pattern, anchor) abort
  let l:scan = {'matches': [], 'regex': a:form.regex}
  let l:view = winsaveview()
  let l:previous_search = @/
  let l:highlight = v:hlsearch
  let l:edcompatible = &edcompatible
  try
    " Pass the pattern through the search register, never through Ex syntax.
    let @/ = a:pattern
    set noedcompatible
    " The n flag runs the callback for each match without changing the buffer.
    execute 'silent keepjumps keeppatterns lockmarks %substitute//\=s:CollectReplaceMatch(l:scan)/ne'
          \ . (&gdefault ? '' : 'g')
  finally
    let @/ = l:previous_search
    let v:hlsearch = l:highlight
    let &edcompatible = l:edcompatible
    call winrestview(l:view)
  endtry
  let a:form.matches = l:scan.matches
  let a:form.pattern = a:pattern
  let a:form.tick = b:changedtick
  let a:form.index = empty(l:scan.matches) ? -1 : 0
  for l:match_index in range(len(l:scan.matches))
    let l:match = l:scan.matches[l:match_index]
    if l:match.start[0] > a:anchor[0] || (l:match.start[0] == a:anchor[0] && l:match.start[1] >= a:anchor[1])
      let a:form.index = l:match_index
      break
    endif
  endfor
endfunction

function! s:ExpandReplaceText(template, groups) abort
  if empty(a:groups)
    return [a:template]
  endif
  let l:lines = ['']
  let l:offset = 0
  while 1
    let [l:token, l:start, l:end] = matchstrpos(a:template, '\$[$0-9]\|\\[n\\]', l:offset)
    if l:start < 0
      let l:lines[-1] .= strpart(a:template, l:offset)
      return l:lines
    endif
    let l:lines[-1] .= strpart(a:template, l:offset, l:start - l:offset)
    if l:token ==# '\n'
      call add(l:lines, '')
    elseif l:token ==# '$$' || l:token ==# '\\'
      let l:lines[-1] .= l:token[0]
    else
      let l:group = a:groups[str2nr(l:token[1])]
      if !empty(l:group)
        let l:lines[-1] .= l:group[0]
        call extend(l:lines, l:group[1:])
      endif
    endif
    let l:offset = l:end
  endwhile
endfunction

function! s:ApplyReplaceEdits(edits) abort
  " Bottom-up byte offsets stay valid, including when an edit changes line count.
  let &l:undolevels = &l:undolevels
  let l:changed = 0
  for l:edit in reverse(copy(a:edits))
    let [l:first, l:start] = l:edit.match.start
    let [l:last, l:end] = l:edit.match.end
    let l:old = getline(l:first, l:last)
    let l:new = copy(l:edit.lines)
    let l:new[0] = strpart(l:old[0], 0, l:start) . l:new[0]
    let l:new[-1] .= strpart(l:old[-1], l:end)
    if l:changed
      undojoin
    endif
    call setline(l:first, l:new[:len(l:old) - 1])
    if len(l:new) > len(l:old)
      undojoin
      call append(l:last, l:new[len(l:old):])
    elseif len(l:new) < len(l:old)
      undojoin
      call deletebufline(bufnr('%'), l:first + len(l:new), l:last)
    endif
    let l:changed = 1
  endfor
endfunction

function! s:UpdateReplaceTarget(form, pattern, replacement, action) abort
  let l:stale = a:pattern !=# a:form.pattern || b:changedtick != a:form.tick
  if l:stale
    call s:RescanReplaceMatches(a:form, a:pattern, [line('.'), col('.') - 1])
  endif
  let l:message = ''
  if a:form.index >= 0
    if !l:stale && a:action ==# 'next'
      let a:form.index = (a:form.index + 1) % len(a:form.matches)
    elseif a:action ==# 'previous'
      let a:form.index = (a:form.index + len(a:form.matches) - 1) % len(a:form.matches)
    elseif index(['one', 'all'], a:action) >= 0
      if !&modifiable
        return 'The original buffer is no longer modifiable'
      endif
      let l:matches = a:action ==# 'all' ? a:form.matches : [a:form.matches[a:form.index]]
      let l:edits = []
      for l:match in l:matches
        let l:lines = s:ExpandReplaceText(a:replacement, l:match.groups)
        if l:lines !=# l:match.text
          call add(l:edits, {'match': l:match, 'lines': l:lines})
        endif
      endfor
      if empty(l:edits)
        let l:message = 'Replacement matches the original text · '
        if a:action ==# 'one'
          let a:form.index = (a:form.index + 1) % len(a:form.matches)
        endif
      else
        let l:anchor = copy(l:edits[0].match.start)
        if a:action ==# 'one'
          let l:lines = l:edits[0].lines
          let l:anchor[0] += len(l:lines) - 1
          let l:anchor[1] = strlen(l:lines[-1]) + (len(l:lines) == 1 ? l:anchor[1] : 0)
        endif
        call s:ApplyReplaceEdits(l:edits)
        let l:message = printf('Replaced %d · ', len(l:edits))
        call s:RescanReplaceMatches(a:form, a:pattern, l:anchor)
      endif
    endif
  endif

  call s:ClearReplaceHighlights(a:form)
  if a:form.index < 0
    return l:message . 'No matches'
  endif
  let l:selected = a:form.matches[a:form.index]
  let [l:line, l:column] = l:selected.start
  call cursor(l:line, l:column + 1)
  normal! zv
  let l:length = max([1, strlen(l:selected.text[0])])
  let a:form.highlights = [matchadd('Search', a:pattern), matchaddpos('IncSearch', [[l:line, l:column + 1, l:length]], 11)]
  return l:message . printf('Match %d of %d', a:form.index + 1, len(a:form.matches))
endfunction

augroup VimConfigReplace
  autocmd!
  autocmd BufWinEnter * call <SID>ReplaceTargetEntered()
augroup END

command! FindReplace call <SID>OpenReplace()
nnoremap <silent> <Leader>ra <Cmd>FindReplace<CR>
