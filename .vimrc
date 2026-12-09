" general settings and theme related
syntax on
set number
set relativenumber
set background=dark
set hlsearch
set termguicolors
set backspace=indent,eol,start
colorscheme dracula
let g:airline_powerline_fonts = 1
let g:auto_save = 1
set directory^=$HOME/.vim/tmp//
autocmd FileType markdown,gitcommit setlocal spell
autocmd VimEnter * highlight SpellBad ctermfg=black ctermbg=magenta
set autoread
autocmd FocusGained,BufEnter,CursorHold,CursorHoldI * checktime

" indent guides
let g:indent_guides_enable_on_vim_startup = 1

" rainbow brackets
let g:rainbow_active = 1

" fzf related
nnoremap <S-f> :Ag<CR>
nnoremap <Leader>f :Files<CR>
let g:fzf_layout = { 'down':  '35%'}
set timeoutlen=1000 ttimeoutlen=0

" tabs
let g:airline#extensions#tabline#enabled = 1
nnoremap <Tab> :bn<CR>
nnoremap <S-Tab> :bp<CR>

" split and navigations
set splitright
nnoremap <Leader>s :vsp %<CR>
nnoremap <Up> :wincmd k<CR>
nnoremap <Down> :wincmd j<CR>
nnoremap <Left> :wincmd h<CR>
nnoremap <Right> :wincmd l<CR>

" buffer bye
nnoremap <Leader>q :Bdelete<CR>

" nerdtree and outline
nnoremap <Leader>m :NERDTreeToggle<CR>
nnoremap <Leader>o :CocOutline<CR>
let NERDTreeShowHidden=1
augroup NERDTreeMappings
    autocmd!
    autocmd FileType nerdtree nnoremap <buffer> <Tab> <Nop>
    autocmd FileType nerdtree nnoremap <buffer> <S-Tab> <Nop>
    autocmd FileType nerdtree nnoremap <buffer> + :vertical resize +5<CR>
    autocmd FileType nerdtree nnoremap <buffer> - :vertical resize -5<CR>
augroup END

" ale
let g:ale_linters={
\   'python': ['pyright'],
\}
highlight ALEError cterm=underline
highlight ALEWarning cterm=underline

function! s:VisualSelectionLines() abort
    let l:register = getreginfo('z')
    let l:unnamed = getreginfo('"')
    let l:view = winsaveview()
    try
        " Let Vim interpret the active selection, including blockwise yanks.
        silent noautocmd lockmarks keepjumps normal! "zy
        return getreg('z', 1, 1)
    finally
        call setreg('z', l:register)
        call setreg('"', {'points_to': get(l:unnamed, 'points_to', '0')})
        call winrestview(l:view)
    endtry
endfunction

function! s:CloseClipboardDiff() abort
    let l:source = get(t:, 'vim_config_clipboard_diff_source', 0)
    if l:source
        tabclose
        call win_gotoid(l:source)
    endif
endfunction

function! s:SetupClipboardDiffPane(label, lines, syntax) abort
    setlocal buftype=nofile bufhidden=wipe nobuflisted noswapfile
    execute 'silent keepalt file ' . fnameescape(printf('[%s %d]', a:label, bufnr('%')))
    call setline(1, a:lines)
    let &l:syntax = a:syntax
    setlocal nomodified nomodifiable
    let b:vim_config_clipboard_diff = 1
    nnoremap <buffer> <Tab> <Cmd>wincmd w<CR>
    nnoremap <buffer> <S-Tab> <Cmd>wincmd W<CR>
    nnoremap <buffer> q <Cmd>call <SID>CloseClipboardDiff()<CR>
endfunction

function! s:DiffSelectionAndClipboard() abort
    if !has('clipboard')
        echo 'Vim cannot access the system clipboard'
        return
    endif

    let l:syntax = empty(&l:syntax) ? &l:filetype : &l:syntax
    let l:clipboard = getreg('+', 1, 1)
    let l:selection = s:VisualSelectionLines()
    let l:source = win_getid()
    keepalt tabnew
    let t:vim_config_clipboard_diff_source = l:source
    let l:complete = 0
    try
        call s:SetupClipboardDiffPane('Selection', l:selection, l:syntax)
        keepalt rightbelow vnew
        call s:SetupClipboardDiffPane('Clipboard', l:clipboard, l:syntax)
        diffthis
        wincmd h
        diffthis
        let l:complete = 1
    finally
        if !l:complete
            call s:CloseClipboardDiff()
        endif
    endtry
endfunction

function! OpenGithubFile() range
  if &buftype !=# '' || empty(bufname('%'))
    echo 'No file in the current buffer'
    return
  endif

  let l:git = 'git -C ' . shellescape(expand('%:p:h'))
  let l:revision = systemlist(l:git . ' rev-parse --show-prefix --verify HEAD')
  if v:shell_error || len(l:revision) != 2
    echo 'Could not resolve a Git commit for this file'
    return
  endif
  let [l:prefix, l:commit] = l:revision

  let l:remote_url = trim(system(l:git . ' config --get remote.origin.url'))
  if v:shell_error || empty(l:remote_url)
    echo 'Could not find an origin remote for this file'
    return
  endif
  let l:remote_url = substitute(l:remote_url, '\c^git@github\.com:', 'https://github.com/', '')
  let l:remote_url = substitute(l:remote_url, '\.git$', '', '')

  let l:file = l:prefix . expand('%:t')
  let l:file = substitute(l:file, '[ %#?]', '\=printf("%%%02X", char2nr(submatch(0)))', 'g')
  let l:anchor = '#L' . a:firstline
  if a:lastline > a:firstline
    let l:anchor .= '-L' . a:lastline
  endif
  let l:url = l:remote_url . '/blob/' . l:commit . '/' . l:file . l:anchor

  " Open the URL in the default web browser
  if has('mac')
    call system('open ' . shellescape(l:url) . ' &')  " macOS
  elseif has('unix')
    call system('xdg-open ' . shellescape(l:url) . ' &')  " Linux
  elseif has('win32') || has('win64')
    call system('start ' . shellescape(l:url))  " Windows
  endif
endfunction

set foldlevelstart=20

" hotkeys
vnoremap <Leader>cp "+y
nnoremap <Leader>p :let @+=expand('%:.')<CR>
vnoremap // y/\V<C-R>=escape(@",'/\')<CR><CR>
xnoremap <Leader>d <Cmd>call <SID>DiffSelectionAndClipboard()<CR>
nnoremap <Leader>gf <Cmd>call OpenGithubFile()<CR>
xnoremap <Leader>gf :call OpenGithubFile()<CR>

