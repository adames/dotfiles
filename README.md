# dotfiles

[![lint](https://github.com/adames/dotfiles/actions/workflows/lint.yml/badge.svg)](https://github.com/adames/dotfiles/actions/workflows/lint.yml)

The terminal, the same on every Mac I sit at.

```
Ghostty → tmux (C-Space) → zsh (vi-mode, fzf, zoxide) → Neovim (Space leader)
```

This repo is the portable part: zsh, tmux, editor and git configs, and
nothing else. It installs no packages, needs no sudo and touches no
system settings. What a particular machine needs beyond that —
packages, OS defaults, more configs — belongs to an
[overlay](docs/architecture.md#overlays), a separate repo.

It deploys one of two sets:

| | Guest machine (no overlay) | Owned machine (overlay) |
|---|---|---|
| git settings, zsh, tmux keys | yes | yes |
| starship and ripgrep configs (inert unless installed) | yes | yes |
| Editor | plugin-free `vimrc`, for vim and Neovim | full Neovim config, which fetches plugins |
| PATH (`.zshenv`, `.zprofile`) | no | yes |
| `check-configs` in `~/.local/bin` | no | yes |

On its own, then, it is near empty: nothing is downloaded, PATH is left
alone and nothing lands in a bin directory. That is the set for a Mac
someone else administers, where only approved software may run.

One `bootstrap.sh`, idempotent — re-running it is the only verb. Edit
`configs/`, never the deployed copy: bootstrap *copies* files out, so a
fix made to `~/.zshrc` lasts until the next run and then silently
vanishes. `check-configs` exists to catch exactly that.

## Install

```sh
git clone https://github.com/adames/dotfiles.git ~/dotfiles
~/dotfiles/bootstrap.sh
```

It never silently clobbers. The first time it replaces a file it didn't
write, the old one is kept as `<file>.pre-dotfiles`, and its contents
carry forward into the local layer ours reads last: a displaced
`~/.gitconfig` becomes `~/.gitconfig.local` (identity, credential
helpers), a displaced `~/.zshrc` seeds `~/.zshrc.local`.
Machine-specific settings go in those `.local` files from then on — `git config --file ~/.gitconfig.local`, not `--global`,
which the next run would revert.

Every tool is optional. The zsh config turns on `starship`, `fzf`,
`fd`, `zoxide` and the zsh plugins only where each is already
installed, and works on stock zsh with none of them. `tmux.conf` and
the editor config sit unused if their program is absent. On an owned
machine `delta`, `tree-sitter`, `pyright-langserver` and `tsc` are
optional too — without them git pages with `less`, nvim uses plain
syntax, and the language servers stay off.

### Guest machines

```sh
git clone https://github.com/adames/dotfiles.git ~/dotfiles
~/dotfiles/bootstrap.sh
~/dotfiles/bin/check-configs   # run from the clone; it is not installed
```

The plugin-free editor keeps the Space leader, the options and the
`Space b…` buffer keys; `-` opens the built-in file browser. The `f…`,
`gd`/`gr`/`K` and `Space tv` rows of the Keys table need the full
Neovim config.

A guest machine that once had the fuller set deployed still has those
files. Neovim will not start with both `init.lua` and `init.vim`, and
the plugins it downloaded are still on disk:

```sh
rm ~/.config/nvim/init.lua ~/.config/nvim/lazy-lock.json ~/.config/nvim/after/plugin/keymaps.lua
rm -rf ~/.local/share/nvim/lazy
rm -f ~/.local/bin/check-configs ~/.local/bin/ws-doctor   # the second is its old name
```

An old `~/.zshenv` and `~/.zprofile` from this repo are harmless (they
only add Homebrew directories that exist, then read `~/.zshenv.local`);
to drop them, `mv ~/.zshenv.local ~/.zshenv && rm ~/.zprofile`.

## Keys

The modifier sets the scope: bare keys are vim's, `C-Space` is tmux's,
`Space` is Neovim's leader. `C-Space ?` lists every tmux binding; each
nvim map carries a `desc`.

| Where | Keys | Does |
|---|---|---|
| tmux | `C-Space h/j/k/l` | move between panes |
| tmux | `C-Space v` / `s` | split right / below, in the pane's directory |
| tmux | `C-Space z` / `x` / `&` | zoom pane / kill pane / kill window (no confirm) |
| tmux | `C-Space d` / `r` | detach / reload `tmux.conf` |
| tmux | `C-Space C-Space` | a literal `C-Space` to the program inside |
| zsh | `Esc` | vi normal mode on the command line |
| zsh | `C-r` / `C-t` / `M-c` | fzf: history / files / cd |
| zsh | `z <dir>` | zoxide jump |
| nvim | `Space ff` / `fg` / `fb` / `gs` | files / live grep / buffers / git status |
| nvim | `-` | parent directory as a buffer (oil) |
| nvim | `gd` / `gr` / `K` | definition / references / hover |
| nvim | `Space rn` / `Space =` | rename symbol / format buffer |
| nvim | `Space bn` / `bp` / `bd` / `bo` | next / previous / delete buffer / close others |
| nvim | `Space tv` | open this file in a tmux pane to the right |

The terminal emulator has one requirement: left Option must send Alt
(`M-c` above). In Ghostty that is `macos-option-as-alt = left`; in
iTerm2, Left Option → Esc+.

## Verify

```sh
check-configs        # does every deployed config still match configs/?
                     # (guest machine: ~/dotfiles/bin/check-configs)
tests/run-all.sh     # pure-bash critical path
```

`check-configs` reads the same manifest bootstrap deploys from, so its
coverage can't drift from reality. The tests deploy into a throwaway
`HOME` and look at what lands, never grep source text.

## Troubleshoot

| Symptom | Fix |
|---|---|
| `python3` or `node` is the wrong version | a shell that missed `~/.zshenv`/`~/.zprofile` — re-run bootstrap, then `exec zsh` |
| Config edit not live | you edited the deployed copy — fix `configs/`, re-run bootstrap |
| `M-c` types `ç` | the terminal isn't sending left Option as Alt — see Keys |

## Layout

```
~/dotfiles/
├── bootstrap.sh    # entry point
├── lib/            # logging, install_file, the deploy manifest, the overlay hook
├── bin/            # check-configs
├── configs/        # tmux, zsh, nvim, vimrc, git, starship, ripgrep
├── tests/          # run-all.sh + the critical-path tests CI runs
└── docs/           # architecture
```
