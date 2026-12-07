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

function! DiffYankAndClipboard()
    " Get the syntax highlighting of the current file
    let l:syntax = &syntax

    " Check if the scratch buffers already exist
    let s:left_buf = bufexists('Yank') ? bufnr('Yank') : -1
    let s:right_buf = bufexists('Clipboard') ? bufnr('Clipboard') : -1

    " If both buffers exist, close them and return (toggle behavior)
    if s:left_buf > 0 && s:right_buf > 0
        execute 'bd! ' . s:left_buf
        execute 'bd! ' . s:right_buf
        return
    endif

    " Open left scratch buffer for yanked text
    vnew Yank
    setlocal buftype=nofile bufhidden=wipe nobuflisted noswapfile
    call setline(1, split(getreg('"'), "\n"))
    execute 'setlocal syntax=' . l:syntax
    diffthis

    " Open right scratch buffer for clipboard text
    vnew Clipboard
    setlocal buftype=nofile bufhidden=wipe nobuflisted noswapfile
    call setline(1, split(getreg('+'), "\n"))
    execute 'setlocal syntax=' . l:syntax
    diffthis

    " Move back to the left buffer
    wincmd h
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
nnoremap <Leader>d :call DiffYankAndClipboard()<CR>
nnoremap <Leader>gf <Cmd>call OpenGithubFile()<CR>
xnoremap <Leader>gf :call OpenGithubFile()<CR>

