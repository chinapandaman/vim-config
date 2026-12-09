#!/bin/sh
set -eu

cd "$(dirname "$0")"

print_vimrc() {
    cat plugins.vimrc .vimrc search.vimrc coc.vimrc replace.vimrc key-hints.vimrc
}

if [ "${1-}" = --print-vimrc ]; then
    print_vimrc
    exit
fi

vim_home=$HOME
vim_dir="$vim_home/.vim"
mkdir -p "$vim_dir/autoload" "$vim_dir/tmp"
setup_dir=$(mktemp -d "$vim_dir/.setup.XXXXXX")
markdown_preview_dir="$vim_dir/plugged/markdown-preview.nvim"
markdown_preview_backup=

restore_markdown_preview() {
    backup_checkout="$markdown_preview_backup/markdown-preview.nvim"
    if [ -e "$backup_checkout" ] || [ -L "$backup_checkout" ]; then
        if [ -e "$markdown_preview_dir" ] || [ -L "$markdown_preview_dir" ]; then
            mv "$markdown_preview_dir" "$setup_dir/failed-markdown-preview" || return 1
        fi
        mv "$backup_checkout" "$markdown_preview_dir" || return 1
    fi
    rmdir "$markdown_preview_backup"
}

cleanup() {
    if [ -n "$markdown_preview_backup" ] && ! restore_markdown_preview; then
        printf 'Could not restore Markdown Preview. The backup is in %s\n' "$markdown_preview_backup" >&2
    fi
    rm -rf "$setup_dir"
}
trap cleanup 0
trap 'exit 1' HUP INT TERM

if [ ! -s "$vim_dir/autoload/plug.vim" ]; then
    curl -fsSL https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim -o "$setup_dir/plug.vim"
    mv "$setup_dir/plug.vim" "$vim_dir/autoload/plug.vim"
fi

# GitHub redirects the old NERDTree URL, but vim-plug compares the origin directly.
nerdtree_dir="$vim_dir/plugged/nerdtree"
if [ -e "$nerdtree_dir/.git" ]; then
    nerdtree_origin=$(git -C "$nerdtree_dir" remote get-url origin 2>/dev/null || :)
    case ${nerdtree_origin%.git} in
        https://github.com/scrooloose/nerdtree|https://git::@github.com/scrooloose/nerdtree|\
        git@github.com:scrooloose/nerdtree|ssh://git@github.com/scrooloose/nerdtree)
            git -C "$nerdtree_dir" remote set-url origin "${nerdtree_origin%scrooloose/nerdtree*}preservim/nerdtree.git"
            ;;
    esac
fi

run_plug() {
    if ! VIM_CONFIG_SETUP_DIR="$vim_dir" vim -N -u "$PWD/plugins.vimrc" --noplugin -n -i NONE -es \
        -V1"$setup_dir/plug.log" \
        --cmd 'let g:plug_home = $VIM_CONFIG_SETUP_DIR . "/plugged"' \
        --cmd 'execute "source " . fnameescape($VIM_CONFIG_SETUP_DIR . "/autoload/plug.vim")' \
        "$@" \
        -c 'if &filetype ==# "vim-plug" && search("^x ", "nw") | echom join(getline(1, "$"), "\n") | cquit | endif' \
        -c 'qall!'; then
        cat "$setup_dir/plug.log" >&2
        return 1
    fi
}

print_vimrc > "$setup_dir/vimrc"

# Both Markdown Preview repositories use the same checkout directory.
if [ -e "$markdown_preview_dir/.git" ]; then
    markdown_preview_origin=$(git -C "$markdown_preview_dir" config --get remote.origin.url 2>/dev/null || :)
    markdown_preview_origin=${markdown_preview_origin%/}
    case ${markdown_preview_origin%.git} in
        https://github.com/iamcco/markdown-preview.nvim|http://github.com/iamcco/markdown-preview.nvim|\
        https://git::@github.com/iamcco/markdown-preview.nvim|git@github.com:iamcco/markdown-preview.nvim|\
        ssh://git@github.com/iamcco/markdown-preview.nvim)
            markdown_preview_backup=$(mktemp -d "$vim_dir/markdown-preview-backup.XXXXXX")
            mv "$markdown_preview_dir" "$markdown_preview_backup/"
            ;;
    esac
fi

run_plug -c 'PlugInstall --sync'
# vim-plug skips the install hook for a checkout left by a failed download.
if [ ! -x "$vim_dir/plugged/fzf/bin/fzf" ] && ! command -v fzf >/dev/null 2>&1; then
    run_plug -c 'if has_key(g:plugs, "fzf") | PlugInstall! --sync fzf | endif'
fi
if [ -n "$markdown_preview_backup" ]; then
    run_plug -c 'execute "source " . fnameescape(g:plugs["markdown-preview.nvim"].dir . "autoload/mkdp/util.vim")' \
        -c 'if !mkdp#util#server_ready() | echom "Markdown Preview server could not be installed." | cquit | endif'
fi
cp coc-settings.json "$vim_dir/coc-settings.json"
cp "$setup_dir/vimrc" "$vim_home/.vimrc"
if [ -n "$markdown_preview_backup" ]; then
    saved_markdown_preview=$markdown_preview_backup
    markdown_preview_backup=
    printf 'Original Markdown Preview checkout saved in %s\n' "$saved_markdown_preview"
fi

cat > "$setup_dir/clean.vim" <<'VIM'
" Use vim-plug's declared paths and unlink symlinks without traversing them.
let s:declared = map(values(g:plugs), {_, spec -> spec.dir})
for s:path in globpath(g:plug_home, '*', 1, 1, 1)
    let s:type = getftype(s:path)
    if index(['dir', 'link'], s:type) < 0 || !empty(filter(copy(s:declared), {_, dir -> stridx(dir, s:path . '/') == 0}))
        continue
    endif
    if delete(s:path, s:type ==# 'dir' ? 'rf' : '') != 0
        echoerr 'Could not remove retired Vim plugin ' . s:path
        cquit
    endif
endfor
VIM
run_plug -S "$setup_dir/clean.vim"
