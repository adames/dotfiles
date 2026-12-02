# dotfiles

[![lint](https://github.com/adames/dotfiles/actions/workflows/lint.yml/badge.svg)](https://github.com/adames/dotfiles/actions/workflows/lint.yml)

The terminal, the same on every Mac I sit at.

```
Ghostty → tmux (C-Space) → zsh (vi-mode, fzf, zoxide) → Neovim (Space leader)
```

This repo is the portable part: zsh, tmux, Neovim, git, starship and
ripgrep configs, and nothing else. It installs no packages, needs no
sudo and touches no system settings, so it is safe on a Mac someone
else administers. What a particular machine needs beyond that —
packages, OS defaults, more configs — belongs to an
[overlay](docs/architecture.md#overlays), a separate repo.

One `bootstrap.sh`, idempotent — re-running it is the only verb. Edit
`configs/`, never the deployed copy: bootstrap *copies* files out, so a
fix made to `~/.zshrc` lasts until the next run and then silently
vanishes. `ws-doctor` exists to catch exactly that.

## Install

```sh
git clone https://github.com/adames/dotfiles.git ~/dotfiles
~/dotfiles/bootstrap.sh
```

It never silently clobbers. The first time it replaces a file it didn't
write, the old one is kept as `<file>.pre-dotfiles`, and its contents
carry forward into the local layer ours reads last: a displaced
`~/.gitconfig` becomes `~/.gitconfig.local` (identity, credential
helpers), displaced zsh files seed `~/.zshenv.local` and
`~/.zshrc.local`. Machine-specific settings go in those `.local` files
from then on — `git config --file ~/.gitconfig.local`, not `--global`,
which the next run would revert.

The configs expect these on PATH and degrade without them: `tmux`,
`nvim`, `starship`, `fzf`, `fd`, `rg`, `zoxide`. `delta`,
`tree-sitter`, `pyright-langserver` and `tsc` are optional — without
them git pages with `less`, nvim uses plain syntax, and the language
servers stay off.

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
ws-doctor            # does every deployed config still match configs/?
tests/run-all.sh     # pure-bash critical path
```

`ws-doctor` reads the same manifest bootstrap deploys from, so its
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
├── bin/            # ws-doctor
├── configs/        # tmux, zsh, nvim, git, starship, ripgrep
├── tests/          # run-all.sh + the critical-path tests CI runs
└── docs/           # architecture
```
