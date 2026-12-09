#!/bin/sh
set -eu

cd "$(dirname "$0")"
check_home=$HOME
vim_dir="$check_home/.vim"
coc_dir="$check_home/.config/coc"
if [ -n "${XDG_CONFIG_HOME:-}" ] && [ -d "$XDG_CONFIG_HOME" ]; then
    coc_dir="$XDG_CONFIG_HOME/coc"
fi
minimum_vim=9.0.0438
minimum_node=22.15.0
check_dir=$(mktemp -d "${TMPDIR:-/tmp}/vim-config-status.XXXXXX")
trap 'rm -rf "$check_dir"' 0
trap 'exit 1' HUP INT TERM

issues=0
report() {
    printf '  %-9s %s\n' "$1" "$2"
    case "$1" in
        MISSING|UPDATE|SETUP|ERROR) issues=$((issues + 1)) ;;
    esac
}

probe_vim() {
    vim -Nu NONE --noplugin -n -i NONE -es "$@" -c 'qall!'
}

check_command() {
    if command -v "$1" >/dev/null 2>&1; then
        report OK "$1"
    else
        report "$2" "$1. $3"
    fi
}

check_file() {
    if [ ! -f "$1" ]; then
        report SETUP "Missing $2. Run sh setup.sh."
    elif ! cmp -s "$1" "$3"; then
        report SETUP "$2 differs from the repo. Run sh setup.sh."
    else
        report OK "$2 matches the repo."
    fi
}

github_origin() {
    origin=${1%/}
    origin=${origin%.git}
    case "$origin" in
        https://github.com/*|http://github.com/*|https://*@github.com/*|ssh://*@github.com/*)
            printf '%s\n' "${origin#*github.com/}" ;;
        git@github.com:*) printf '%s\n' "${origin#git@github.com:}" ;;
        *) printf '%s\n' "$origin" ;;
    esac
}

check_fzf() {
    if [ ! -x "$1/bin/fzf" ] && ! command -v fzf >/dev/null 2>&1; then
        report SETUP 'fzf binary is missing. Run sh setup.sh.'
        return
    fi

    # fzf.vim can require a newer binary than the base plugin does.
    fzf_minimum=
    fzf_vim="$vim_dir/plugged/fzf.vim/autoload/fzf/vim.vim"
    if [ -r "$fzf_vim" ]; then
        fzf_minimum=$(sed -n "s/^let s:min_version = '\\([0-9.][0-9.]*\\)'$/\\1/p" "$fzf_vim")
    fi
    if VIM_CONFIG_STATUS_PLUGIN="$1" VIM_CONFIG_STATUS_FZF_MINIMUM="${fzf_minimum:-0}" probe_vim \
        -c 'execute "source " . fnameescape($VIM_CONFIG_STATUS_PLUGIN . "plugin/fzf.vim")' \
        -c 'call fzf#exec($VIM_CONFIG_STATUS_FZF_MINIMUM, 1)' </dev/null; then
        report OK 'fzf binary is ready.'
    else
        report UPDATE 'fzf is outdated or unusable. Run :call fzf#install() in Vim or update fzf on PATH.'
    fi
}

check_plugins() {
    if [ ! -s "$vim_dir/autoload/plug.vim" ]; then
        report SETUP 'vim-plug is missing. Run sh setup.sh to install it and the plugins.'
        return
    fi
    report OK 'vim-plug is installed.'
    if [ "$vim_ready" -eq 0 ] || ! command -v git >/dev/null 2>&1; then
        report CHECK 'Plugin checks require a supported Vim and Git.'
        return
    fi

    if ! VIM_CONFIG_STATUS_DIR="$vim_dir" VIM_CONFIG_STATUS_MANIFEST="$check_dir/plugins" \
        probe_vim -c 'let g:plug_home = $VIM_CONFIG_STATUS_DIR . "/plugged"' \
        -c 'execute "source " . fnameescape($VIM_CONFIG_STATUS_DIR . "/autoload/plug.vim")' \
        -c 'source plugins.vimrc' \
        -c 'call writefile(map(copy(g:plugs_order), {_, name -> join([name, g:plugs[name].dir, get(g:plugs[name], "uri", "")], "\t")}), $VIM_CONFIG_STATUS_MANIFEST)'; then
        report ERROR 'Could not read plugin declarations from plugins.vimrc.'
        return
    fi

    installed=0
    declared=0
    tab=$(printf '\t')
    while IFS="$tab" read -r name directory expected_origin; do
        declared=$((declared + 1))
        if [ ! -d "$directory" ]; then
            report SETUP "$name is missing. Run sh setup.sh."
        elif [ -n "$expected_origin" ] &&
            [ "$(github_origin "$(git -C "$directory" config --get remote.origin.url 2>/dev/null || :)")" != "$(github_origin "$expected_origin")" ]; then
            report SETUP "$name has a different origin from plugins.vimrc."
        else
            installed=$((installed + 1))
            if [ "$name" = fzf ]; then
                check_fzf "$directory"
            elif [ "$name" = markdown-preview.nvim ]; then
                if VIM_CONFIG_STATUS_PLUGIN="$directory" probe_vim \
                    -c 'execute "source " . fnameescape($VIM_CONFIG_STATUS_PLUGIN . "autoload/mkdp/util.vim")' \
                    -c 'if !mkdp#util#server_ready() | cquit | endif'; then
                    report OK 'Markdown Preview server is ready.'
                else
                    report SETUP 'Markdown Preview server is missing or stale. Run :MarkdownPreview in a Markdown buffer.'
                fi
            fi
        fi
    done < "$check_dir/plugins"
    printf '  %s of %s configured Vim plugins match.\n' "$installed" "$declared"
}

printf '%s\n' 'Requirements'
vim_ready=0
if ! command -v vim >/dev/null 2>&1; then
    report MISSING "Install Vim $minimum_vim or newer."
elif probe_vim -c "if !has('patch-$minimum_vim') | cquit | endif"; then
    vim_ready=1
    report OK "$(vim --version | sed -n '1p')"
else
    report UPDATE "Vim needs to be $minimum_vim or newer."
fi

if ! command -v node >/dev/null 2>&1; then
    report MISSING "Install a supported Node.js LTS release, at least $minimum_node."
elif node -e '
    const current = process.versions.node.split(".").map(Number)
    const minimum = process.argv[1].split(".").map(Number)
    for (let index = 0; index < minimum.length; index++) {
        if (current[index] !== minimum[index]) process.exit(current[index] < minimum[index] ? 1 : 0)
    }
' "$minimum_node"; then
    report OK "Node.js $(node --version)"
else
    report UPDATE "Node.js $(node --version) needs to be $minimum_node or newer. Use a patched LTS release."
fi
check_command npm MISSING 'Install npm for Coc extension setup.'
check_command git MISSING 'Install Git for plugin setup and Git integration.'
check_command curl MISSING 'Install curl for the vim-plug bootstrap.'
check_command rg MISSING 'Install ripgrep for F and \ag.'

printf '\n%s\n' 'Vim setup'
if sh ./setup.sh --print-vimrc > "$check_dir/vimrc"; then
    check_file "$check_home/.vimrc" '~/.vimrc' "$check_dir/vimrc"
else
    report ERROR 'Could not assemble the repo Vim config.'
fi
check_file "$vim_dir/coc-settings.json" '~/.vim/coc-settings.json' coc-settings.json
check_plugins

printf '\n%s\n' 'Coc extensions'
if [ "$vim_ready" -eq 0 ]; then
    report CHECK 'Configured Coc extension checks require a supported Vim.'
elif VIM_CONFIG_STATUS_EXTENSIONS="$check_dir/extensions" VIM_CONFIG_STATUS_COC_DIR="$coc_dir" probe_vim \
    -c 'source coc.vimrc' \
    -c 'let g:missing_coc_extensions = VimConfigMissingCocExtensions($VIM_CONFIG_STATUS_COC_DIR . "/extensions", g:coc_global_extensions)' \
    -c 'call writefile(map(copy(g:coc_global_extensions), {_, name -> (index(g:missing_coc_extensions, name) < 0 ? "OK" : "SETUP") . "\t" . name}), $VIM_CONFIG_STATUS_EXTENSIONS)'; then
    tab=$(printf '\t')
    while IFS="$tab" read -r state extension; do
        if [ "$state" = OK ]; then
            report OK "$extension"
        else
            report SETUP "$extension. Run sh setup.sh to install it."
        fi
    done < "$check_dir/extensions"
else
    report ERROR "Could not check Coc extension registrations in $coc_dir/extensions/package.json."
fi

printf '\n%s\n' 'Optional features and tools'
if [ "$vim_ready" -eq 1 ] && probe_vim -c 'if !has("clipboard") | cquit | endif'; then
    report OK 'Vim has clipboard support.'
else
    report OPTIONAL 'Use a clipboard-enabled Vim build for clipboard mappings, such as vim-gtk3 on Debian.'
fi
report CHECK 'Use a Powerline-compatible terminal font for Airline separators, such as a Nerd Font.'
if command -v batcat >/dev/null 2>&1; then
    report OK 'batcat (fzf preview highlighting)'
else
    check_command bat OPTIONAL 'Adds syntax highlighting to fzf previews.'
fi
check_command go OPTIONAL 'Install the Go toolchain if you use coc-go.'
if [ -x "$coc_dir/extensions/coc-go-data/bin/gopls" ] || command -v gopls >/dev/null 2>&1; then
    report OK 'gopls'
else
    report OPTIONAL 'Install gopls with :CocCommand go.install.gopls if you use coc-go.'
fi
for tool in opencode gh lazygit delta zellij pudb; do
    check_command "$tool" OPTIONAL 'Install if you use it in your workflow.'
done

if [ "$issues" -eq 0 ]; then
    printf '\n%s\n' 'Vim setup is ready.'
else
    printf '\n%s\n' 'Address the required setup items above and rerun sh status.sh.'
    exit 1
fi
