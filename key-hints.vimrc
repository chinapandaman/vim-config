scriptencoding utf-8

" Each row has a key, a description, an optional statusline label, and a check.
let s:common = [
      \ ['F', 'Global fuzzy search (use a leading quote for an exact match)', 'Fuzzy search',
      \   {-> exists(':Rg') == 2 && executable('rg') && !get(maparg('F', 'n', 0, 1), 'buffer', 0)}],
      \ ['<Leader>f', 'Find files', 'Files', {-> exists(':Files') == 2}],
      \ ['<Leader>ag', 'Toggle advanced search, seeded from the clipboard', 'Advanced search', {-> exists('*SearchBuffer')}],
      \ ['<Leader>m', 'Toggle NERDTree', 'Tree', {-> exists(':NERDTreeToggle') == 2}],
      \ [':noh', 'Clear search highlighting', 'Clear search', {-> v:hlsearch && !empty(@/)}],
      \ ]
let s:file_context = [
      \ ['z=', 'Show spelling suggestions for the word under the cursor', 'Fix spelling', {-> &filetype ==# 'markdown' && &l:spell && s:CursorOnMisspelling()}],
      \ [':MarkdownPreview', 'Preview Markdown in the browser', '', {-> &filetype ==# 'markdown' && s:NamedFile() && exists(':MarkdownPreview') == 2}],
      \ ['za', 'Toggle the YAML fold under the cursor', 'Fold', {-> &filetype ==# 'yaml' && foldlevel('.') > 0}],
      \ ['gx', 'Open the link under the cursor', 'Open link', {-> s:CursorOnLink()}],
      \ ['<Leader>o', 'Open the symbol outline', 'Outline', {-> exists(':CocOutline') == 2 && s:CocProvider('documentSymbol')}],
      \ ['gd', 'Go to definition', 'Definition', {-> s:CocProvider('definition')}],
      \ ['gr', 'Go to references', 'Refs', {-> s:CocProvider('reference')}],
      \ ['<Leader>rn', 'Rename symbol', 'Rename', {-> &modifiable && s:CocProvider('rename')}],
      \ ['<Leader>gf', 'Open this line on GitHub', 'GitHub', {-> s:GithubHint()}],
      \ ['<Leader>ra', 'Find and replace in the current buffer', 'Find & replace', {-> &modifiable && exists(':FindReplace') == 2}],
      \ ]
let s:file = [
      \ ['<Leader>s', 'Split this file to the right', 'Split', {-> s:NamedFile()}],
      \ ['<Leader>q', 'Close the current buffer', 'Close', {-> &buflisted && exists(':Bdelete') == 2}],
      \ ['zz', 'Center the view on the current line', 'Center', {-> 1}],
      \ ]
let s:path_copy = [
      \ ['<Leader>p', 'Copy the relative path', 'Copy path', {-> 1}],
      \ ['<Leader>P', 'Copy the absolute path', 'Copy full path', {-> 1}],
      \ ]
let s:visual = [
      \ ['<Leader>d', 'Diff the selection against the clipboard', 'Diff', {-> has('clipboard')}],
      \ ['<Leader>cp', 'Copy the selection to the clipboard', 'Copy', {-> has('clipboard')}],
      \ ['//', 'Search for the selected text', 'Search selection', {-> 1}],
      \ ['<Leader>gf', 'Open the selected lines on GitHub', 'GitHub', {-> s:GithubHint()}],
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
let s:clipboard_diff = [
      \ ['<Tab>', 'Switch between the comparison panes', 'Switch pane', {-> winnr('$') > 1}],
      \ ['q', 'Close the clipboard diff tab', 'Close diff', {-> exists('t:vim_config_clipboard_diff_source')}],
      \ ]
let s:tree = [
      \ ['+', 'Widen NERDTree', 'Widen', {-> winwidth(0) < &columns}],
      \ ['-', 'Narrow NERDTree', 'Narrow', {-> winwidth(0) < &columns}],
      \ ]

let s:hint_context_changed = 0
let s:github_hint_generation = 0
let s:statusline_padding = '%#Pmenu# %@%*'
let s:statusline_expr_prefix = '%!' . string(s:statusline_padding) . ' . ('
let s:inherited_statusline = '%!' . expand('<SID>') . 'KeyHintsInheritedStatusline()'
let s:statusline_expr_offset = strlen(s:statusline_expr_prefix)
let s:footer_statuslineopt = 'maxheight:2,fixedheight'
let s:footer_statuslines = {}

function! s:NamedFile() abort
  return &buftype ==# '' && !empty(bufname('%'))
endfunction

function! s:CopyPathHints() abort
  return has('clipboard') && exists('*VimConfigFilePath') && !empty(VimConfigFilePath(1))
        \ ? s:path_copy : []
endfunction

function! s:CursorOnMisspelling() abort
  let l:position = getcurpos()
  try
    " spellbadword() moves to the start of the mistake, which may be ahead of the cursor.
    let l:word = spellbadword()[0]
    let l:start = col('.')
    return l:start <= l:position[2] && l:position[2] < l:start + strlen(l:word)
  catch /^Vim\%((\a\+)\)\=:E756:/
    return 0
  finally
    call setpos('.', l:position)
  endtry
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
  let l:dir = FugitiveGitDir()
  if empty(l:dir)
    return 0
  endif
  if FugitiveConfigGet('remote.origin.url', l:dir) !~? '^\%(https\?://github\.com/\|git@github\.com:\)'
    return 0
  endif
  if FugitiveExecute(['rev-parse', '--verify', 'HEAD'], l:dir).exit_status != 0
    return 0
  endif
  let l:result = FugitiveExecute(['--literal-pathspecs', 'ls-files', '--error-unmatch', '--', expand('%:p')], l:dir)
  return l:result.exit_status == 0
endfunction

function! s:GithubHint() abort
  let l:context = [expand('%:p'), s:github_hint_generation]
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
  elseif get(b:, 'vim_config_clipboard_diff', 0)
    let l:items = s:clipboard_diff
  elseif exists('b:vim_config_replace')
    let l:items = s:replace
  elseif exists('b:search_root')
    let l:items = s:search + s:common
  elseif get(b:, 'vim_config_search_preview', 0)
    let l:items = s:search_preview + s:common
  elseif &filetype ==# 'nerdtree'
    let l:items = s:tree + s:CopyPathHints() + s:common
  elseif &buftype ==# ''
    let l:items = s:file_context + s:common + s:file + s:CopyPathHints()
  else
    let l:items = s:common
  endif

  let l:rows = []
  for [l:key, l:description, l:short, l:Available] in l:items
    if a:compact && l:short is v:null
      continue
    endif
    if l:key[0] !=# ':' && index(['z=', 'za', 'zz'], l:key) < 0 && empty(maparg(l:key, a:mode))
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

function! s:SuggestSpelling(count) abort
  " Keep the command area clear for Vim's suggestion list.
  call s:HideFooter()
  call feedkeys((a:count ? a:count : '') . 'z=', 'in')
endfunction

function! s:RecordInheritedCommandHeight() abort
  let l:previous = tabpagenr('#')
  if &cmdheight == 2 && l:previous > 0 && gettabvar(l:previous, 'vim_config_key_hints_raised_cmdheight', 0)
    let t:vim_config_key_hints_raised_cmdheight = 1
  endif
endfunction

function! s:RestoreCommandHeight() abort
  if get(t:, 'vim_config_key_hints_raised_cmdheight', 0)
    if &cmdheight == 2
      setlocal cmdheight=1
    endif
    unlet t:vim_config_key_hints_raised_cmdheight
  endif
endfunction

function! s:RecordInheritedStatuslineOptions() abort
  if &l:statuslineopt !=# s:footer_statuslineopt
    return
  endif
  " A split copies local options from its source window.
  let l:tab = tabpagenr()
  let l:window = winnr('#')
  if l:window == 0 && tabpagenr('#') > 0
    let l:tab = tabpagenr('#')
    let l:window = tabpagewinnr(l:tab)
  endif
  if l:window > 0
    let l:saved = gettabwinvar(l:tab, l:window, 'vim_config_key_hints_statuslineopts', {})
    if has_key(l:saved, bufnr('%'))
      let w:vim_config_key_hints_statuslineopts = {bufnr('%'): l:saved[bufnr('%')]}
    endif
  endif
endfunction

function! s:KeyHintsInheritedStatusline() abort
  let l:format = &g:statusline
  if l:format =~# '^%!'
    let l:format = eval(strpart(l:format, 2))
  elseif empty(l:format)
    let l:format = '%<%f %h%m%r' . (&ruler ? '%=%l,%c %P' : '')
  endif
  return s:statusline_padding . l:format
endfunction

function! s:ReserveFooterRow(enable) abort
  if !exists('+statuslineopt')
    return 0
  endif
  let l:bottom = &lines - &cmdheight
  let l:can_reserve = a:enable
  let l:windows = []
  for l:window in getwininfo()
    if l:window.tabnr != tabpagenr()
      continue
    endif
    let l:id = l:window.winid
    let l:format = getwinvar(l:id, '&l:statusline')
    let l:local_options = getwinvar(l:id, '&l:statuslineopt')
    " Vim remembers window-local options for each buffer displayed there.
    let l:buffer = l:window.bufnr
    let l:saved = getwinvar(l:id, 'vim_config_key_hints_statuslineopts', {})
    let l:original_options = v:null
    if l:local_options ==# s:footer_statuslineopt
      " A window can also pick up the buffer's cached options from another window.
      let l:original_options = get(l:saved, l:buffer,
            \ getbufvar(l:buffer, 'vim_config_key_hints_statuslineopt', v:null))
    elseif has_key(l:saved, l:buffer)
      call remove(l:saved, l:buffer)
    endif
    let l:base = l:format
    if stridx(l:format, s:statusline_expr_prefix) == 0
      let l:base = '%!' . strpart(l:format, s:statusline_expr_offset, strlen(l:format) - s:statusline_expr_offset - 1)
    elseif stridx(l:format, s:statusline_padding) == 0
      let l:base = strpart(l:format, strlen(s:statusline_padding))
    elseif l:format =~# '^%!<SNR>\d\+_KeyHintsInheritedStatusline()$'
      let l:base = ''
    endif

    let l:at_bottom = l:window.status_height > 0
          \ && l:window.winrow + l:window.winbar + l:window.height + l:window.status_height - 1 == l:bottom
    if l:at_bottom
      let l:options = l:original_options is v:null ? l:local_options : l:original_options
      let l:options = empty(l:options) ? &g:statuslineopt : l:options
      " Keep custom local expressions in their original option and sandbox.
      let l:custom_expression = l:base =~# '^%!\|[\[{]' && l:base !~# '^%!airline#statusline(\d\+)$'
      if (l:original_options is v:null && l:format ==# l:base && l:window.status_height > 1)
            \ || (!empty(l:options) && l:options !~# '\%(^\|,\)maxheight:2\%($\|,\)')
            \ || l:custom_expression
        let l:can_reserve = 0
      endif
    endif
    call add(l:windows, [l:id, l:buffer, l:format, l:base, l:at_bottom, l:local_options, l:original_options, l:saved])
  endfor

  let l:bottom_windows = {}
  let l:changed = 0
  for [l:id, l:buffer, l:format, l:base, l:at_bottom, l:local_options, l:original_options, l:saved] in l:windows
    let l:target = l:base
    if l:can_reserve && l:at_bottom
      if l:local_options !=# s:footer_statuslineopt
        " Keep the reserved row when Airline rebuilds its statusline during window changes.
        let l:original_options = l:local_options
        call setbufvar(l:buffer, 'vim_config_key_hints_statuslineopt', l:original_options)
        call setwinvar(l:id, '&statuslineopt', s:footer_statuslineopt)
      endif
      if l:original_options isnot v:null && !has_key(l:saved, l:buffer)
        let l:saved[l:buffer] = l:original_options
        call setwinvar(l:id, 'vim_config_key_hints_statuslineopts', l:saved)
      endif
      if empty(l:base)
        let l:target = s:inherited_statusline
      elseif l:base =~# '^%!'
        let l:target = s:statusline_expr_prefix . strpart(l:base, 2) . ')'
      else
        let l:target = s:statusline_padding . l:base
      endif
      let l:bottom_windows[l:id] = l:target
    elseif l:original_options isnot v:null
      call setwinvar(l:id, '&statuslineopt', l:original_options)
    endif
    if l:target !=# l:format
      call setwinvar(l:id, '&statusline', l:target)
      let l:changed = 1
    endif
  endfor
  if l:changed
    redrawstatus
  endif
  " Only draw across the screen when every bottom window has room for the bar.
  let l:reserved = !empty(l:bottom_windows)
        \ && empty(filter(keys(l:bottom_windows), 'getwininfo(str2nr(v:val))[0].status_height != 2'))
  let s:footer_statuslines = l:reserved ? l:bottom_windows : {}
  return l:reserved
endfunction

function! s:ScreenRowText(row) abort
  return trim(join(map(range(1, &columns), 'screenstring(a:row, v:val)'), ''))
endfunction

function! s:CanShowFooter() abort
  return &buftype !=# 'terminal' && empty(getcmdwintype()) && bufname('%') !~# '^list:///'
endfunction

function! s:FooterMode() abort
  if !s:CanShowFooter()
    return ''
  endif
  let l:mode = mode(1)
  if index(['v', 'V', "\<C-V>"], l:mode) >= 0
    return 'x'
  endif
  return l:mode ==# 'n' ? 'n' : ''
endfunction

function! s:RecoverFooterAfterCallback() abort
  if g:vim_config_key_hints_footer == 0 || !get(g:, 'vim_config_key_hints_statusline', 1)
        \ || empty(s:FooterMode()) || !empty(state('msw'))
    return
  endif
  let l:position = popup_getpos(g:vim_config_key_hints_footer)
  let l:row = get(l:position, 'line', &lines)
  let l:blank = empty(trim(screenstring(l:row, 2))) && empty(s:ScreenRowText(l:row))
  let l:visible = get(l:position, 'visible', 0)
  " The legacy footer shares its row with messages and waits for them to clear.
  let l:missing = !l:visible && (l:blank || !empty(s:footer_statuslines))
  let l:repaint = l:visible && l:blank
  " Airline can rebuild its statuslines while Vim is waiting for input.
  let l:layout_changed = !empty(filter(copy(s:footer_statuslines),
        \ 'getwinvar(str2nr(v:key), "&l:statusline") !=# v:val'))
  if s:hint_context_changed || l:missing || l:repaint || l:layout_changed
    call s:RefreshFooter(l:repaint)
    if get(popup_getpos(g:vim_config_key_hints_footer), 'visible', 0)
      redraw
    endif
  endif
endfunction

function! s:RefreshFooter(...) abort
  let s:hint_context_changed = 0
  if !s:CanShowFooter()
    " Keep the editor layout stable while a picker is open.
    call s:HideFooter()
    return
  endif
  let l:enabled = get(g:, 'vim_config_key_hints_statusline', 1)
  let l:reserved = s:ReserveFooterRow(l:enabled)
  let l:multiline_statusline = exists('+statuslineopt')
  if !l:enabled || l:multiline_statusline
    call s:RestoreCommandHeight()
  endif
  " If the statusline has no room for hints, keep the command area at its current height.
  if !l:enabled || (l:multiline_statusline && !l:reserved && &cmdheight < 2)
    call s:HideFooter()
    return
  endif

  if mode(1) ==# 'c' && getcmdtype() ==# ':'
    if !empty(state('m'))
      return
    endif
    " Keep the prompt and the statusline used by wildmenu clear.
    let l:footer = g:vim_config_key_hints_footer
    let l:position = popup_getpos(l:footer)
    let l:row = max([1, &lines - &cmdheight - 1])
    if get(l:position, 'visible', 0) && (l:position.line != l:row || l:position.width != &columns)
      call popup_move(l:footer, {'line': l:row, 'minwidth': &columns})
      redraw
    endif
    return
  endif
  let l:mode = s:FooterMode()
  if empty(l:mode)
    call s:HideFooter()
    return
  endif

  let l:key = s:DisplayKey('<Leader>?')
  let l:text = ' ' . l:key . ' Keys'
  if strdisplaywidth(l:text) >= &columns
    call s:HideFooter()
    return
  endif

  " Older Vim builds use the bottom command-area row for hints.
  if !l:reserved && &cmdheight < 2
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
  if !l:reserved && !empty(l:position) && !l:position.visible && exists('*screenstring')
    " Leave multiline command output visible until Vim clears the last row.
    let l:bottom = s:ScreenRowText(&lines)
    if !empty(l:bottom) && l:bottom !=# trim(get(getbufline(winbufnr(l:footer), 1), 0, ''))
      return
    endif
  endif
  let l:row = l:reserved ? &lines - &cmdheight - 1 : &lines
  let l:geometry = {'line': l:row, 'minwidth': &columns}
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
  if l:position.line != l:row || l:position.width != &columns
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
    " Coc can start reading picker input before SafeState fires.
    autocmd BufEnter list:///* call <SID>HideFooter()
    autocmd SafeState,VimResized * call <SID>RefreshFooter()
    if exists('##SafeStateAgain') && exists('*screenstring')
      autocmd SafeStateAgain * call <SID>RecoverFooterAfterCallback()
    endif
    autocmd CmdlineEnter * call <SID>RefreshFooter()
    autocmd CmdlineLeave : call <SID>HideFooter()
    autocmd TabNew * call <SID>RecordInheritedCommandHeight()
    if exists('+statuslineopt')
      autocmd WinNew * call <SID>RecordInheritedStatuslineOptions()
    endif
  endif
augroup END

let g:vim_config_key_hints_footer = get(g:, 'vim_config_key_hints_footer', 0)
if exists('*popup_create') && exists('##SafeState') && exists('*screenstring') && exists('*timer_start')
  " Some timer callbacks repaint Vim without triggering SafeStateAgain.
  call timer_stop(get(g:, 'vim_config_key_hints_recovery_timer', -1))
  let g:vim_config_key_hints_recovery_timer = timer_start(200,
        \ {timer -> s:RecoverFooterAfterCallback()}, {'repeat': -1})
endif
" Drop the old inline hints if this file is re-sourced in a running Vim.
if exists('*VimConfigKeyHintsAirline') && exists('*airline#remove_statusline_func')
  call airline#remove_statusline_func('VimConfigKeyHintsAirline')
  delfunction VimConfigKeyHintsAirline
  call airline#update_statusline()
endif

command! KeyHints call <SID>Show('n')
nnoremap <silent> <Leader>? <Cmd>call <SID>Show('n')<CR>
xnoremap <silent> <Leader>? <Cmd>call <SID>Show('x')<CR>
if exists('*popup_create') && exists('##SafeState') && empty(maparg('z=', 'n'))
  nnoremap z= <Cmd>call <SID>SuggestSpelling(v:count)<CR>
endif
call s:RequestCocHints()
