# Vim Config

IDE like vim config inspired by SpaceVim.

Press `\?` (`<Leader>?`) in Normal or Visual mode to see the shortcuts available in the current buffer.

## Setup

Start with a read-only check of the required tools, installed Vim config, plugins, Coc extensions, and optional tools. The check returns a nonzero status when required items need attention. [Status script](status.sh)

```sh
sh status.sh
```

Once the requirements are available, run `sh setup.sh`. It installs missing Vim plugins and Coc extensions, writes the Vim and Coc config files, and removes retired plugins from `~/.vim/plugged`. Then rerun `sh status.sh`. [Setup script](setup.sh)

To update your installed Coc extensions during setup, run `sh setup.sh --update-coc`.

The check uses this repo’s standard installation paths. For LazyGit, the included example config uses `delta` for diffs. [Example config](lazygit-config.yml)
