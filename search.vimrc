scriptencoding utf-8

" Editable search fields occupy lines 1-5; results start after the help/status.
let s:search_header_lines = 8
let s:search_text_fields = [1, 4, 5]
let s:search_field_labels = {1: 'Search: ', 4: 'Include: ', 5: 'Exclude: '}

function! s:FindSearchPanel() abort
  let l:panel = {'buffer': -1, 'preview': -1}
  for l:buffer in getbufinfo()
    if getbufvar(l:buffer.bufnr, '&buftype') !=# 'nofile'
      continue
    endif
    if has_key(l:buffer.variables, 'search_root') && has_key(l:buffer.variables, 'search_target_winid')
      let l:panel.buffer = l:buffer.bufnr
    elseif has_key(l:buffer.variables, 'search_preview_file') || get(l:buffer.variables, 'vim_config_search_preview', 0)
      let l:panel.preview = l:buffer.bufnr
    endif
  endfor
  return l:panel
endfunction

let s:search_panel = s:FindSearchPanel()

function! SearchBuffer()
  if bufexists(s:search_panel.buffer) || bufexists(s:search_panel.preview)
    call CloseSearchBuffers()
    return
  endif

  let l:target_winid = win_getid()
  let l:root = getcwd()
  if executable('git')
    let l:git_root = systemlist('git -C ' . shellescape(l:root) . ' rev-parse --show-toplevel 2>/dev/null')
    if v:shell_error == 0 && !empty(l:git_root)
      let l:root = l:git_root[0]
    endif
  endif

  let l:preferred_height = max([s:search_header_lines + 8, &lines * 3 / 5])
  let l:height = min([l:preferred_height, max([1, &lines - &cmdheight - 4])])
  execute 'botright ' . l:height . 'split'
  execute 'keepalt buffer ' . s:NewSearchScratch()
  let s:search_panel.buffer = bufnr('%')
  silent! keepalt file [Advanced\ search]
  setlocal winfixheight nonumber norelativenumber signcolumn=no foldcolumn=0 nowrap
  setlocal cursorline nospell noautoindent nosmartindent nocindent
  let b:autopairs_enabled = 0
  let b:coc_enabled = 0
  let b:auto_save = 0
  let b:search_root = l:root
  let b:search_target_winid = l:target_winid
  let b:search_locations = []
  let b:search_result_lines = []
  let b:search_match_positions = {}

  " Search is line-oriented. Seed it with the first line of the clipboard.
  let l:clipboard = split(getreg('+'), "\n", 1)
  call setline(1, [s:search_field_labels[1] . get(l:clipboard, 0, ''),
        \ 'Regex: off', 'Match case: off', s:search_field_labels[4], s:search_field_labels[5],
        \ 'Tab Field · Enter Search · o Open · q Close',
        \ 'Root: ' . b:search_root, 'Status: enter a search term, then press Enter'])
  call matchadd('Title', '\%<6l^\%(Search\|Regex\|Match case\|Include\|Exclude\):')
  call cursor(1, strlen(s:search_field_labels[1]) + 1)

  nnoremap <silent> <buffer> <CR> :call SearchEnter()<CR>
  inoremap <silent> <buffer> <CR> <Esc><Cmd>call <SID>SubmitSearch()<CR>
  nnoremap <silent> <buffer> <Tab> <Cmd>call <SID>NextSearchField()<CR>
  inoremap <silent> <buffer> <Tab> <Cmd>call <SID>NextSearchField()<CR>
  nnoremap <silent> <buffer> <Leader>u <Cmd>call <SID>ClearSearchField()<CR>
  nnoremap <silent> <buffer> <Leader>x <Cmd>call ToggleSearchOption(2)<CR>
  nnoremap <silent> <buffer> <Leader>r :call ToggleSearchOption(2)<CR>
  nnoremap <silent> <buffer> <Leader>c :call ToggleSearchOption(3)<CR>
  nnoremap <silent> <buffer> o :call OpenFileFromSearchResult()<CR>
  nnoremap <silent> <buffer> q <Cmd>call CloseSearchBuffers()<CR>

  augroup SearchPreview
    autocmd! * <buffer>
    " Preview filetype detection must be able to trigger FileType and Syntax.
    autocmd CursorMoved <buffer> ++nested call PreviewSearchResult()
  augroup END
  call s:SearchPreviewWindow()
endfunction

function! CloseSearchBuffers()
  let l:buffers = [s:search_panel.preview, s:search_panel.buffer]
  let l:target = getbufvar(s:search_panel.buffer, 'search_target_winid', -1)
  let l:in_panel = index(l:buffers, bufnr('%')) >= 0
  let s:search_panel = {'buffer': -1, 'preview': -1}
  for l:bufnr in l:buffers
    if bufexists(l:bufnr)
      execute 'bwipeout! ' . l:bufnr
    endif
  endfor
  if l:in_panel && l:target > 0
    call win_gotoid(l:target)
  endif
endfunction

function! s:NextSearchField() abort
  let l:field = s:search_text_fields[(index(s:search_text_fields, line('.')) + 1) % len(s:search_text_fields)]
  call cursor(l:field, strlen(getline(l:field)) + 1)
  startinsert!
endfunction

function! s:ClearSearchField() abort
  let l:label = get(s:search_field_labels, line('.'), '')
  if !empty(l:label)
    call setline('.', l:label)
    startinsert!
  endif
endfunction

function! s:NewSearchScratch() abort
  " Allocate unlisted buffers without running hooks meant for file buffers.
  noautocmd let l:buffer = bufadd('')
  call setbufvar(l:buffer, '&buftype', 'nofile')
  call setbufvar(l:buffer, '&bufhidden', 'hide')
  call setbufvar(l:buffer, '&swapfile', 0)
  return l:buffer
endfunction

function! SearchEnter()
  if line('.') == 2 || line('.') == 3
    call ToggleSearchOption(line('.'))
  else
    call s:SubmitSearch()
  endif
endfunction

function! s:SubmitSearch() abort
  let l:had_results = !empty(b:search_locations)
  call ExecuteSearch()
  if !l:had_results && !empty(b:search_locations)
    call cursor(s:search_header_lines + 1, 1)
  endif
endfunction

function! ToggleSearchOption(line_number)
  let l:label = a:line_number == 2 ? 'Regex: ' : 'Match case: '
  call setline(a:line_number, l:label . (getline(a:line_number) ==# l:label . 'on' ? 'off' : 'on'))
  call ExecuteSearch()
endfunction

function! s:SearchField(line_number, label)
  let l:line = getline(a:line_number)
  if stridx(l:line, a:label . ':') != 0
    throw 'Keep the ' . a:label . ': field on line ' . a:line_number
  endif
  " Remove the one separator space, preserving whitespace in the search term.
  return substitute(strpart(l:line, strlen(a:label) + 1), '^ ', '', '')
endfunction

function! s:SearchGlobs(value)
  let l:patterns = []
  for l:part in split(a:value, ',')
    let l:pattern = trim(l:part)
    if empty(l:pattern)
      continue
    endif
    if l:pattern[0] ==# '!'
      throw 'Use the Exclude field instead of a leading ! in a glob'
    endif
    let l:pattern = substitute(l:pattern, '^\./', '', '')
    " A directory name is shorthand for its entire subtree.
    if l:pattern =~# '/$' || isdirectory(b:search_root . '/' . l:pattern)
      let l:pattern = substitute(l:pattern, '/\+$', '', '') . '/**'
    endif
    call add(l:patterns, l:pattern)
  endfor
  return l:patterns
endfunction

function! s:SearchJsonText(value)
  if has_key(a:value, 'text')
    return a:value.text
  endif
  " ripgrep encodes non-UTF-8 paths and lines as base64. Decode to raw bytes.
  let l:alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
  let l:bits = 0
  let l:count = 0
  let l:escaped = ''
  for l:char in split(a:value.bytes, '\zs')
    if l:char ==# '='
      break
    endif
    let l:bits = l:bits * 64 + stridx(l:alphabet, l:char)
    let l:count += 6
    if l:count >= 8
      let l:count -= 8
      let l:divisor = float2nr(pow(2, l:count))
      let l:escaped .= printf('\x%02x', l:bits / l:divisor)
      let l:bits = l:bits % l:divisor
    endif
  endfor
  return eval('"' . l:escaped . '"')
endfunction

function! ExecuteSearch()
  let l:position = getpos('.')
  let b:search_locations = []
  let b:search_result_lines = []
  let b:search_match_positions = {}
  if line('$') > s:search_header_lines
    execute (s:search_header_lines + 1) . ',$delete _'
  endif
  " A new search must not leave an unrelated preview visible.
  let l:preview = bufwinid(s:search_panel.preview)
  if l:preview != -1
    call win_execute(l:preview, 'call ' . expand('<SID>') . 'ResetSearchPreview()')
  elseif bufexists(s:search_panel.preview)
    execute 'bwipeout! ' . s:search_panel.preview
    let s:search_panel.preview = -1
  endif

  let l:stderr = tempname()
  try
    if !executable('rg')
      throw 'ripgrep (rg) is required; install it and ensure it is on PATH'
    endif
    let l:term = s:SearchField(1, 'Search')
    let l:regex = trim(s:SearchField(2, 'Regex'))
    let l:case = trim(s:SearchField(3, 'Match case'))
    let l:include = s:SearchGlobs(s:SearchField(4, 'Include'))
    let l:exclude = s:SearchGlobs(s:SearchField(5, 'Exclude'))
    if index(['on', 'off'], l:regex) < 0 || index(['on', 'off'], l:case) < 0
      throw 'Regex and Match case must be on or off (Enter toggles them)'
    endif
    if empty(l:term)
      call setline(8, 'Status: enter a search term')
      return
    endif

    let l:args = ['rg', '--no-config', '--json', '--hidden', '--no-require-git', '--color=never']
    call add(l:args, l:case ==# 'on' ? '--case-sensitive' : '--ignore-case')
    if l:regex ==# 'off'
      call add(l:args, '--fixed-strings')
    endif
    if !empty(l:include)
      " Overrides alone cannot traverse ignored directories. Limit an
      " unrestricted traversal to explicitly included globs instead.
      call add(l:args, '--no-ignore')
    endif
    for l:pattern in l:include
      call extend(l:args, ['--glob', l:pattern])
    endfor
    for l:pattern in l:exclude
      call extend(l:args, ['--glob', '!' . l:pattern])
    endfor
    " Exclusions win, and Git metadata is never part of a workspace search.
    call extend(l:args, ['--glob', '!.git', '--', l:term, '.'])
    let l:command = 'cd ' . shellescape(b:search_root) . ' && '
          \ . join(map(copy(l:args), 'shellescape(v:val)'), ' ')
          \ . ' 2>' . shellescape(l:stderr)
    let l:output = systemlist(l:command)
    let l:exit_code = v:shell_error

    let l:matches = []
    let l:binary_paths = {}
    for l:line in l:output
      let l:event = json_decode(l:line)
      if get(l:event, 'type', '') ==# 'end' && get(l:event.data, 'binary_offset', v:null) isnot v:null
        let l:binary_paths[s:SearchJsonText(l:event.data.path)] = 1
      endif
      if get(l:event, 'type', '') !=# 'match'
        continue
      endif
      call add(l:matches, l:event.data)
    endfor
    for l:data in l:matches
      " A NUL found later in a file can invalidate earlier JSON matches.
      if has_key(l:binary_paths, s:SearchJsonText(l:data.path))
        continue
      endif
      let l:path = substitute(s:SearchJsonText(l:data.path), '^\./', '', '')
      let l:text = substitute(s:SearchJsonText(l:data.lines), '\r\?\n$', '', '')
      let l:file_path = b:search_root . '/' . l:path
      " Keep locations separate from display text, including paths with colons.
      call add(b:search_locations, [l:file_path, l:data.line_number])
      call add(b:search_result_lines, strtrans(l:path) . ':' . l:data.line_number . ':' . strtrans(l:text))
      if !has_key(b:search_match_positions, l:file_path)
        let b:search_match_positions[l:file_path] = []
      endif
      " rg and matchaddpos() both use byte offsets, including for UTF-8 text.
      " Keep the engine's exact spans instead of translating its regex to Vim.
      for l:match in l:data.submatches
        if l:match.end > l:match.start
          call add(b:search_match_positions[l:file_path],
                \ [l:data.line_number, l:match.start + 1, l:match.end - l:match.start])
        endif
      endfor
    endfor
    call append(s:search_header_lines, b:search_result_lines)
    if l:exit_code > 1
      let l:errors = filereadable(l:stderr) ? join(readfile(l:stderr), ' ') : ''
      throw 'ripgrep: ' . (empty(l:errors) ? 'exit code ' . l:exit_code : l:errors)
    endif
    call setline(8, empty(b:search_locations) ? 'Status: no matches' : 'Status: ' . len(b:search_locations) . ' matching lines')
  catch
    call setline(8, 'Status: error: ' . v:exception)
  finally
    call delete(l:stderr)
    call setpos('.', l:position)
    setlocal nomodified
  endtry
endfunction

function! SearchResultLocation()
  let l:index = line('.') - s:search_header_lines - 1
  if l:index < 0 || l:index >= len(get(b:, 'search_locations', []))
    return []
  endif
  " Do not navigate from an edited result line.
  if getline('.') !=# b:search_result_lines[l:index]
    return []
  endif
  return b:search_locations[l:index]
endfunction

function! OpenFileFromSearchResult()
  let l:location = SearchResultLocation()
  if empty(l:location)
    echo 'Please select a valid search result.'
    return
  endif

  " Reuse the window that opened search, independent of split layout or cwd.
  if !win_gotoid(b:search_target_winid)
    leftabove vnew
  endif
  execute 'edit ' . fnameescape(l:location[0])
  call cursor(l:location[1], 1)
  normal! zz
endfunction

function! PreviewSearchResult()
  let l:location = SearchResultLocation()
  if empty(l:location)
    return
  endif

  let l:positions = get(b:search_match_positions, l:location[0], [])
  let l:preview_winid = s:SearchPreviewWindow()
  if l:preview_winid != -1
    call win_execute(l:preview_winid, 'call ShowSearchPreview(l:location[0], l:location[1])'
          \ . ' | call ' . expand('<SID>') . 'HighlightSearchPreview(l:positions)')
  endif
endfunction

function! s:SearchPreviewWindow() abort
  let l:preview = bufwinid(s:search_panel.preview)
  if l:preview != -1
    return l:preview
  endif
  let l:search_winid = win_getid()
  let l:width = max([1, winwidth(0) / 2])
  try
    try
      execute 'rightbelow vertical ' . l:width . 'split'
    catch /^Vim\%((\a\+)\)\=:E36:/
      belowright split
    endtry
    if bufexists(s:search_panel.preview)
      execute 'keepalt buffer ' . s:search_panel.preview
      call s:StyleSearchPreview()
    else
      execute 'keepalt buffer ' . s:NewSearchScratch()
      call s:ResetSearchPreview()
    endif
    return win_getid()
  catch /^Vim\%((\a\+)\)\=:E36:/
    return -1
  finally
    call win_gotoid(l:search_winid)
  endtry
endfunction

function! s:StyleSearchPreview() abort
  setlocal winfixheight number norelativenumber cursorline signcolumn=no foldcolumn=0
endfunction

function! s:ResetSearchPreview() abort
  " Keep the preview window in the panel. A fresh scratch buffer resets syntax.
  if exists('b:search_preview_file')
    let l:old_bufnr = bufnr('%')
    call s:ClearSearchPreviewHighlights(l:old_bufnr)
    execute 'keepalt buffer ' . s:NewSearchScratch()
    execute 'bwipeout! ' . l:old_bufnr
  endif
  let s:search_panel.preview = bufnr('%')
  let b:vim_config_search_preview = 1
  silent! keepalt file [Search\ preview]
  call s:StyleSearchPreview()
  setlocal modifiable noreadonly
  call setline(1, 'Select a result to preview it')
  setlocal nomodified nomodifiable readonly
  nnoremap <silent> <buffer> q <Cmd>call CloseSearchBuffers()<CR>
endfunction

function! s:ClearSearchPreviewHighlights(buffer)
  " Matches belong to windows, so remove only our overlays before reuse.
  for l:winid in win_findbuf(a:buffer)
    for l:id in getwinvar(l:winid, 'search_preview_match_ids', [])
      silent! call matchdelete(l:id, l:winid)
    endfor
    call setwinvar(l:winid, 'search_preview_match_ids', [])
    call setwinvar(l:winid, 'search_preview_match_buffer', -1)
  endfor
endfunction

function! s:HighlightSearchPreview(positions)
  if get(w:, 'search_preview_match_buffer', -1) == bufnr('%')
    return
  endif
  call s:ClearSearchPreviewHighlights(bufnr('%'))
  " Batches of eight also work with older Vim versions.
  let l:start = 0
  while l:start < len(a:positions)
    call add(w:search_preview_match_ids,
          \ matchaddpos('Search', a:positions[l:start : l:start + 7], 10))
    let l:start += 8
  endwhile
  let w:search_preview_match_buffer = bufnr('%')
  augroup SearchPreviewHighlights
    autocmd! * <buffer>
    autocmd BufWinLeave <buffer> call <SID>ClearSearchPreviewHighlights(str2nr(expand('<abuf>')))
  augroup END
endfunction

function! ShowSearchPreview(file_path, line_number)
  if get(b:, 'search_preview_file', '') ==# a:file_path
    call JumpToSearchPreviewLine(a:line_number)
    return
  endif

  " Filetype detection remembers that it already ran for this buffer while
  " inside an autocommand. A fresh scratch buffer resets that state and any
  " language-specific buffer settings when moving to a different file.
  if exists('b:search_preview_file')
    call s:ResetSearchPreview()
  endif

  try
    let l:lines = readfile(a:file_path)
  catch
    let l:lines = ['Unable to read ' . a:file_path, v:exception]
  endtry

  setlocal modifiable noreadonly
  silent! %delete _
  call setline(1, empty(l:lines) ? [''] : l:lines)
  let b:search_preview_file = a:file_path
  execute 'silent! keepalt file ' . fnameescape('[Preview] ' . strtrans(fnamemodify(a:file_path, ':t')))

  " Detect from the source filename and contents. Do not clear 'filetype'
  " first: even assigning an empty value marks detection as already done.
  filetype on
  execute 'doautocmd <nomodeline> filetypedetect BufRead ' . fnameescape(a:file_path)
  let &l:syntax = &l:filetype
  setlocal nomodified nomodifiable readonly
  call JumpToSearchPreviewLine(a:line_number)
endfunction

function! JumpToSearchPreviewLine(line_number)
  call cursor(min([max([a:line_number, 1]), line('$')]), 1)
  normal! zz
endfunction

nnoremap <Leader>ag :call SearchBuffer()<CR>
