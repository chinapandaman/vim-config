scriptencoding utf-8

" Each row has a key, a description, an optional statusline label, and a check.
let s:common = [
      \ ['F', 'Global fuzzy search (use a leading quote for an exact match)', 'Fuzzy search', {-> exists(':Ag') == 2 && executable('ag')}],
      \ ['<Leader>f', 'Find files', 'Files', {-> exists(':Files') == 2}],
      \ ['<Leader>ag', 'Toggle advanced search, seeded from the clipboard', 'Advanced search', {-> exists('*SearchBuffer')}],
      \ ['<Leader>m', 'Toggle NERDTree', 'Tree', {-> exists(':NERDTreeToggle') == 2}],
      \ ['<Leader>d', 'Diff the unnamed register and clipboard', 'Diff', {-> has('clipboard')}],
      \ [':noh', 'Clear search highlighting', 'Clear search', {-> v:hlsearch && !empty(@/)}],
      \ ]
let s:file_context = [
      \ [':MarkdownPreview', 'Preview Markdown in the browser', '', {-> &filetype ==# 'markdown' && s:NamedFile() && exists(':MarkdownPreview') == 2}],
      \ ['za', 'Toggle the YAML fold under the cursor', 'Fold', {-> &filetype ==# 'yaml' && foldlevel('.') > 0}],
      \ ['gx', 'Open the link under the cursor', 'Open link', {-> s:CursorOnLink()}],
      \ ['<Leader>o', 'Open the symbol outline', 'Outline', {-> exists(':CocOutline') == 2 && s:CocProvider('documentSymbol')}],
      \ ['gd', 'Go to definition', 'Definition', {-> s:CocProvider('definition')}],
      \ ['gr', 'Go to references', 'Refs', {-> s:CocProvider('reference')}],
      \ ['<Leader>rn', 'Rename symbol', 'Rename', {-> &modifiable && s:CocProvider('rename')}],
      \ ['<Leader>gf', 'Open this file on GitHub', 'GitHub', {-> s:GithubHint()}],
      \ ['<Leader>ra', 'Find and replace in the current buffer', 'Find & replace', {-> &modifiable && exists(':FindReplace') == 2}],
      \ ]
let s:file = [
      \ ['<Leader>s', 'Split this file to the right', 'Split', {-> s:NamedFile()}],
      \ ['<Leader>q', 'Close the current buffer', 'Close', {-> &buflisted && exists(':Bdelete') == 2}],
      \ ['<Leader>p', 'Copy the relative file path', 'Copy path', {-> s:NamedFile() && has('clipboard')}],
      \ ['zz', 'Center the view on the current line', 'Center', {-> 1}],
      \ ]
let s:visual = [
      \ ['<Leader>cp', 'Copy the selection to the clipboard', 'Copy', {-> has('clipboard')}],
      \ ['//', 'Search for the selected text', 'Search selection', {-> 1}],
      \ ]
let s:search = [
      \ ['<Tab>', 'Switch between Search, Include, and Exclude', v:null, {-> 1}],
      \ ['<CR>', 'Run search or toggle the option on this line', 'Search', {-> 1}],
      \ ['<Leader>x', 'Toggle regex matching', 'Regex', {-> 1}],
      \ ['<Leader>c', 'Toggle case sensitivity', 'Case', {-> 1}],
      \ ['<Leader>u', 'Clear the current search field', 'Clear field', {-> index([1, 4, 5], line('.')) >= 0}],
      \ ['o', 'Open the selected result', 'Open result', {-> !empty(SearchResultLocation())}],
      \ ['q', 'Close Advanced search', 'Close', {-> 1}],
      \ ]
let s:search_preview = [
      \ ['q', 'Close Advanced search', 'Close', {-> 1}],
      \ ]
let s:replace = [
      \ ['<Tab>', 'Switch between Find and Replace', v:null, {-> 1}],
      \ ['<CR>', 'Go to the next match', v:null, {-> 1}],
      \ ['N', 'Go to the previous match', v:null, {-> 1}],
      \ ['<Leader>x', 'Toggle regex matching', v:null, {-> 1}],
      \ ['<Leader>c', 'Toggle case sensitivity', v:null, {-> 1}],
      \ ['<Leader>s', 'Replace the selected match', v:null, {-> 1}],
      \ ['<Leader>S', 'Replace every match in the buffer', v:null, {-> 1}],
      \ ['<Leader>u', 'Clear the current field', v:null, {-> line('.') <= 2}],
      \ ['q', 'Close find and replace', v:null, {-> 1}],
      \ ]
let s:tree = [
      \ ['+', 'Widen NERDTree', 'Widen', {-> winwidth(0) < &columns}],
      \ ['-', 'Narrow NERDTree', 'Narrow', {-> winwidth(0) < &columns}],
      \ ]

let s:hint_context_changed = 0
let s:github_hint_generation = 0

function! s:NamedFile() abort
  return &buftype ==# '' && !empty(bufname('%'))
endfunction

function! s:CursorOnLink() abort
  if stridx(getline('.'), '://') < 0
    return 0
  endif
  try
    return expand('<cfile>') =~# '^\a[[:alnum:]+.-]*://'
  catch /^Vim\%((\a\+)\)\=:E446:/
    return 0
  endtry
endfunction

function! s:CocHintsReady() abort
  return &buftype ==# '' && exists('*CocActionAsync') && get(g:, 'coc_service_initialized', 0)
        \ && get(g:, 'coc_enabled', 1) && get(b:, 'coc_enabled', 1)
endfunction

function! s:CocProvider(feature) abort
  let l:cache = get(b:, 'vim_config_coc_hints', {})
  return s:CocHintsReady() && get(l:cache, 'filetype', v:null) is# &filetype
        \ && get(l:cache.providers, a:feature, 0)
endfunction

function! s:ReceiveCocHint(buffer, cache, feature, error, ...) abort
  if !empty(a:error) || !bufloaded(a:buffer)
        \ || getbufvar(a:buffer, 'vim_config_coc_hints', {}) isnot a:cache
    return
  endif
  let l:available = !empty(get(a:, 1, 0))
  if l:available != get(a:cache.providers, a:feature, 0)
    let a:cache.providers[a:feature] = l:available
    if a:buffer == bufnr('%')
      let s:hint_context_changed = 1
    endif
  endif
endfunction

function! s:RequestCocHints() abort
  if !s:CocHintsReady()
    return
  endif
  if get(get(b:, 'vim_config_coc_hints', {}), 'filetype', v:null) isnot# &filetype
    let b:vim_config_coc_hints = {'filetype': &filetype, 'providers': {}}
  endif
  let l:buffer = bufnr('%')
  for l:feature in ['documentSymbol', 'definition', 'reference', 'rename']
    call CocActionAsync('hasProvider', l:feature, l:buffer,
          \ function('s:ReceiveCocHint', [l:buffer, b:vim_config_coc_hints, l:feature]))
  endfor
endfunction

function! s:GithubFile() abort
  if !s:NamedFile() || !executable('git') || !exists('*FugitiveGitDir')
    return 0
  endif
  " The binding uses the origin and branch of Vim's working directory.
  let l:dir = FugitiveGitDir()
  if empty(l:dir) || l:dir !=# FugitiveExtractGitDir(getcwd()) || empty(FugitiveHead(0, l:dir))
    return 0
  endif
  if FugitiveConfigGet('remote.origin.url', l:dir) !~? '^\%(https\?://github\.com/\|git@github\.com:\)'
    return 0
  endif
  let l:result = FugitiveExecute(['--literal-pathspecs', 'ls-files', '--error-unmatch', '--', expand('%:p')], l:dir)
  return l:result.exit_status == 0
endfunction

function! s:GithubHint() abort
  let l:context = [expand('%:p'), getcwd(), s:github_hint_generation]
  if get(get(w:, 'vim_config_github_hint', {}), 'context', []) !=# l:context
    let w:vim_config_github_hint = {'context': l:context, 'available': s:GithubFile()}
  endif
  return w:vim_config_github_hint.available
endfunction

function! s:InvalidateGithubHint() abort
  let s:github_hint_generation += 1
  let s:hint_context_changed = 1
endfunction

function! s:DisplayKey(key) abort
  if a:key ==# '<CR>'
    return 'Enter'
  endif
  if a:key ==# '<Tab>'
    return 'Tab'
  endif
  let l:leader = get(g:, 'mapleader', '\')
  let l:prefix = empty(l:leader) || l:leader ==# '\' ? '\' : keytrans(l:leader)
  return stridx(a:key, '<Leader>') == 0 ? l:prefix . strpart(a:key, 8) : a:key
endfunction

function! s:Hints(mode, compact) abort
  if &buftype ==# 'terminal' || !empty(getcmdwintype())
    return []
  endif
  if a:mode ==# 'x'
    let l:items = s:visual
  elseif exists('b:vim_config_replace')
    let l:items = s:replace
  elseif exists('b:search_root')
    let l:items = s:search + s:common
  elseif get(b:, 'vim_config_search_preview', 0)
    let l:items = s:search_preview + s:common
  elseif &filetype ==# 'nerdtree'
    let l:items = s:tree + s:common
  elseif &buftype ==# ''
    let l:items = s:file_context + s:common + s:file
  else
    let l:items = s:common
  endif

  let l:rows = []
  for [l:key, l:description, l:short, l:Available] in l:items
    if a:compact && l:short is v:null
      continue
    endif
    if l:key[0] !=# ':' && index(['za', 'zz'], l:key) < 0 && empty(maparg(l:key, a:mode))
      continue
    endif
    if l:Available()
      call add(l:rows, [s:DisplayKey(l:key), a:compact ? l:short : l:description])
    endif
  endfor
  if a:mode ==# 'n'
    let l:arrows = []
    for [l:direction, l:key, l:arrow] in [['h', '<Left>', '←'], ['j', '<Down>', '↓'], ['k', '<Up>', '↑'], ['l', '<Right>', '→']]
      if winnr(l:direction) != winnr() && !empty(maparg(l:key, 'n'))
        call add(l:arrows, l:arrow)
      endif
    endfor
    if !empty(l:arrows)
      call add(l:rows, [join(l:arrows, ' '), a:compact ? 'Move' : 'Move between splits'])
    endif
  endif
  return l:rows
endfunction

function! s:KeyProperty(key, column) abort
  if empty(prop_type_get('VimConfigKeyHint'))
    call prop_type_add('VimConfigKeyHint', {'highlight': 'Special'})
  endif
  return {'col': a:column, 'length': strlen(a:key), 'type': 'VimConfigKeyHint'}
endfunction

function! s:HideFooter() abort
  if get(popup_getpos(g:vim_config_key_hints_footer), 'visible', 0)
    call popup_hide(g:vim_config_key_hints_footer)
    redraw
  endif
endfunction

function! s:RecordInheritedCommandHeight() abort
  let l:previous = tabpagenr('#')
  if &cmdheight == 2 && l:previous > 0 && gettabvar(l:previous, 'vim_config_key_hints_raised_cmdheight', 0)
    let t:vim_config_key_hints_raised_cmdheight = 1
  endif
endfunction

function! s:FooterRowText() abort
  return trim(join(map(range(1, &columns), 'screenstring(&lines, v:val)'), ''))
endfunction

function! s:RecoverFooterAfterCallback() abort
  if g:vim_config_key_hints_footer == 0 || !get(g:, 'vim_config_key_hints_statusline', 1)
    return
  endif
  " The footer's first key is in column two. Only recover on a blank row.
  let l:repaint = empty(trim(screenstring(&lines, 2))) && empty(s:FooterRowText())
  if s:hint_context_changed || l:repaint
    call s:RefreshFooter(l:repaint)
    if get(popup_getpos(g:vim_config_key_hints_footer), 'visible', 0)
      redraw
    endif
  endif
endfunction

function! s:RefreshFooter(...) abort
  let s:hint_context_changed = 0
  if !get(g:, 'vim_config_key_hints_statusline', 1)
    call s:HideFooter()
    if get(t:, 'vim_config_key_hints_raised_cmdheight', 0)
      if &cmdheight == 2
        setlocal cmdheight=1
      endif
      unlet t:vim_config_key_hints_raised_cmdheight
    endif
    return
  endif

  let l:mode = mode(1)
  if index(['v', 'V', "\<C-V>"], l:mode) >= 0
    let l:mode = 'x'
  endif
  if index(['n', 'x'], l:mode) < 0 || !empty(getcmdwintype()) || &buftype ==# 'terminal'
    call s:HideFooter()
    return
  endif

  let l:key = s:DisplayKey('<Leader>?')
  let l:text = ' ' . l:key . ' Keys'
  if strdisplaywidth(l:text) >= &columns
    call s:HideFooter()
    return
  endif

  " Use the bottom command-area row and leave a row for messages above it.
  if &cmdheight < 2
    try
      setlocal cmdheight=2
      let t:vim_config_key_hints_raised_cmdheight = 1
    catch /^Vim\%((\a\+)\)\=:E36:/
      call s:HideFooter()
      return
    endtry
  endif

  let l:props = [s:KeyProperty(l:key, 2)]
  for [l:key, l:label] in s:Hints(l:mode, 1)
    let l:prefix = l:text . ' · '
    let l:hint = l:prefix . l:key . (empty(l:label) ? '' : ' ' . l:label)
    if strdisplaywidth(l:hint) < &columns
      call add(l:props, s:KeyProperty(l:key, strlen(l:prefix) + 1))
      let l:text = l:hint
    endif
  endfor

  let l:footer = g:vim_config_key_hints_footer
  let l:position = popup_getpos(l:footer)
  if !empty(l:position) && !l:position.visible && exists('*screenstring')
    " Leave multiline command output visible until Vim clears the last row.
    let l:bottom = s:FooterRowText()
    if !empty(l:bottom) && l:bottom !=# trim(get(getbufline(winbufnr(l:footer), 1), 0, ''))
      return
    endif
  endif
  let l:geometry = {'line': &lines, 'minwidth': &columns}
  if empty(l:position)
    let g:vim_config_key_hints_footer = popup_create([{'text': l:text, 'props': l:props}], extend(l:geometry, {
          \ 'col': 1, 'fixed': 1, 'wrap': 0, 'maxheight': 1,
          \ 'highlight': 'Pmenu', 'tabpage': -1, 'zindex': 1,
          \ }))
    return
  endif
  if get(a:, 1, 0) || getbufline(winbufnr(l:footer), 1) !=# [l:text]
    call popup_settext(l:footer, [{'text': l:text, 'props': l:props}])
  endif
  if l:position.line != &lines || l:position.width != &columns
    call popup_move(l:footer, l:geometry)
  endif
  if !l:position.visible
    call popup_show(l:footer)
  endif
endfunction

function! s:PopupKeys(winid, key) abort
  if index(["\<Esc>", 'q'], a:key) >= 0
    call popup_close(a:winid)
  elseif index(['j', 'k', "\<Down>", "\<Up>"], a:key) >= 0
    let l:direction = index(['j', "\<Down>"], a:key) >= 0 ? 1 : -1
    let l:pos = popup_getpos(a:winid)
    if l:direction < 0 || l:pos.lastline < getbufinfo(winbufnr(a:winid))[0].linecount
      call popup_setoptions(a:winid, {'firstline': max([1, l:pos.firstline + l:direction])})
      redraw
    endif
  endif
  return 1
endfunction

function! s:Show(mode) abort
  unlet! w:vim_config_github_hint
  let l:rows = s:Hints(a:mode, 0)
  if empty(l:rows)
    echo 'No key hints for this context'
    return
  endif

  let l:key_width = max(map(copy(l:rows), 'strdisplaywidth(v:val[0])'))
  let l:popup = exists('*popup_create')
  let l:lines = []
  for [l:key, l:label] in l:rows
    let l:text = l:key . repeat(' ', l:key_width - strdisplaywidth(l:key) + 2) . l:label
    call add(l:lines, l:popup ? {'text': l:text, 'props': [s:KeyProperty(l:key, 1)]} : l:text)
  endfor
  if !l:popup
    echo join(l:lines, "\n")
    return
  endif

  let l:search_panel = exists('b:search_root') || get(b:, 'vim_config_search_preview', 0)
  let l:title = a:mode ==# 'x' ? 'Visual' : (l:search_panel ? 'Advanced search' : 'Normal')
  if exists('b:vim_config_replace') && a:mode ==# 'n'
    let l:title = 'Find and replace'
  endif
  let l:maxheight = max([1, &lines - &cmdheight - 5])
  let l:scroll = len(l:lines) > l:maxheight ? ' · j/k scroll' : ''
  call popup_create(l:lines, {
        \ 'title': ' Key hints · ' . l:title . ' · Esc closes' . l:scroll . ' ',
        \ 'pos': 'botleft', 'line': &lines - &cmdheight - 1, 'col': 2,
        \ 'maxheight': l:maxheight,
        \ 'minwidth': 36, 'padding': [0, 1, 0, 1], 'border': [],
        \ 'borderhighlight': ['Title'], 'highlight': 'Pmenu',
        \ 'mapping': 0, 'filter': function('s:PopupKeys'), 'moved': 'any',
        \ })
endfunction

augroup VimConfigKeyHints
  autocmd!
  autocmd BufEnter,FileType,CursorHold * call <SID>RequestCocHints()
  autocmd User CocNvimInit,CocStatusChange call <SID>RequestCocHints()
  autocmd FocusGained,ShellCmdPost * call <SID>InvalidateGithubHint()
  autocmd User FugitiveChanged call <SID>InvalidateGithubHint()
  if exists('*popup_create') && exists('##SafeState')
    autocmd SafeState,VimResized * call <SID>RefreshFooter()
    if exists('##SafeStateAgain') && exists('*screenstring')
      autocmd SafeStateAgain * call <SID>RecoverFooterAfterCallback()
    endif
    autocmd CmdlineEnter * call <SID>HideFooter()
    autocmd TabNew * call <SID>RecordInheritedCommandHeight()
  endif
augroup END

let g:vim_config_key_hints_footer = get(g:, 'vim_config_key_hints_footer', 0)
" Drop the old inline hints if this file is re-sourced in a running Vim.
if exists('*VimConfigKeyHintsAirline') && exists('*airline#remove_statusline_func')
  call airline#remove_statusline_func('VimConfigKeyHintsAirline')
  delfunction VimConfigKeyHintsAirline
  call airline#update_statusline()
endif

command! KeyHints call <SID>Show('n')
nnoremap <silent> <Leader>? <Cmd>call <SID>Show('n')<CR>
xnoremap <silent> <Leader>? <Cmd>call <SID>Show('x')<CR>
call s:RequestCocHints()
