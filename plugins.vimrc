" plugins
call plug#begin()
    Plug 'sainnhe/everforest'
    Plug 'vim-airline/vim-airline'
    Plug 'luochen1990/rainbow'
    Plug 'tpope/vim-fugitive'
    Plug 'junegunn/fzf', { 'do': { -> fzf#install() } }
    Plug 'junegunn/fzf.vim'
    Plug 'tpope/vim-sleuth'
    Plug 'preservim/nerdtree'
    Plug 'moll/vim-bbye'
    Plug 'neoclide/coc.nvim', {'branch': 'release'}
    Plug '907th/vim-auto-save'
    Plug 'pedrohdz/vim-yaml-folds'
    Plug 'sammaji/markdown-preview.nvim', { 'do': { -> mkdp#util#install_sync() }, 'for': ['markdown', 'vim-plug'] }
call plug#end()

