# dotfiles

[![lint](https://github.com/adames/dotfiles/actions/workflows/lint.yml/badge.svg)](https://github.com/adames/dotfiles/actions/workflows/lint.yml)

The terminal, the same on every Mac I sit at.

```
Ghostty → tmux (C-Space) → zsh (vi-mode, fzf, zoxide) → Neovim (Space leader)
```

A handful of config files, one script that puts them in place, and a
check that they stayed there. It installs no packages, asks for no
password and changes no system setting, so it is safe to run on a Mac
that isn't mine.

```sh
git clone https://github.com/adames/dotfiles.git ~/dotfiles
~/dotfiles/bootstrap.sh
```

Idempotent. Re-running it is the only verb.

## The ideas

- **It installs nothing.** Configs only. Packages and OS settings belong
  to whoever owns the machine — on mine, a private
  [overlay](#overlays).
- **A guest until told otherwise.** With no overlay registered it
  assumes the Mac is someone else's: PATH is left alone, nothing lands
  in a bin directory, and the editor config fetches no plugins.
- **A guest never clobbers.** The first file it replaces is kept as
  `<file>.pre-dotfiles`, and its contents carry into a `.local` layer
  that ours reads last. Your identity and credential helpers survive.
- **Every tool is optional.** Each hook checks for its binary first.
  Stock zsh with nothing else installed is enough.
- **Copies, and a check.** Files are copied out, never symlinked, so no
  program can rewrite the repo by rewriting its own config. The cost is
  drift, and `check-configs` reports it.
- **One list, two readers.** `bootstrap.sh` deploys from a manifest and
  `check-configs` verifies against the same one. What is deployed and
  what is checked cannot disagree.
- **Tested by doing.** The tests deploy into a throwaway `HOME` and look
  at what lands. CI rejects bash-4 constructs, because macOS ships
  bash 3.2.

The reasoning is in [docs/architecture.md](docs/architecture.md).

## Two sets

| | Guest (no overlay) | Owned (overlay) |
|---|---|---|
| git settings, zsh, tmux keys | yes | yes |
| starship and ripgrep configs (inert unless installed) | yes | yes |
| Editor | plugin-free `vimrc`, for vim and Neovim | full Neovim config, which fetches plugins |
| PATH (`.zshenv`, `.zprofile`) | no | yes |
| `check-configs` in `~/.local/bin` | no | yes |

Edit `configs/`, never the deployed copy. A fix made to `~/.zshrc`
lasts until the next run and then silently vanishes.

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

On a guest the plugin-free editor keeps the Space leader, the options
and the `Space b…` keys, and `-` opens the built-in file browser. The
`f…`, `gd`/`gr`/`K` and `Space tv` rows need the full config.

The terminal emulator has one requirement: left Option must send Alt
(`M-c` above). In Ghostty that is `macos-option-as-alt = left`; in
iTerm2, Left Option → Esc+.

## Overlays

An overlay is a second repo that owns the rest of a machine. It
registers by writing its path to `~/.local/state/dotfiles/overlay` and
lists its own files in a `manifest`; from then on this repo deploys and
checks both sets, and treats the Mac as owned.

Mine is private. It adds Homebrew, macOS defaults, a few more configs,
and one word that keeps two laptops identical:

| | |
|---|---|
| `mac` | Is this Mac current? Repos against GitHub, deployed configs against the repos, packages against the Brewfile. Changes nothing. |
| `mac sync` | Pull both repos, copy the configs out. No password. |
| `mac upgrade` | Sync, then packages and macOS defaults. |

Change a config on one Mac, push, run `mac sync` on the other.

## Settings that belong to one machine

They go in untracked `.local` files, which ours read last:
`~/.gitconfig.local` for identity, credential helpers and signing,
`~/.zshrc.local` for the shell. Use
`git config --file ~/.gitconfig.local`, not `--global`, which the next
run would revert.

## Verify

```sh
check-configs        # does every deployed config still match configs/?
                     # (guest: ~/dotfiles/bin/check-configs)
tests/run-all.sh     # the tests CI runs
```

## Troubleshoot

| Symptom | Fix |
|---|---|
| Config edit not live | you edited the deployed copy — fix `configs/`, re-run bootstrap |
| `python3` or `node` is the wrong version | a shell that missed `~/.zshenv`/`~/.zprofile` — re-run bootstrap, then `exec zsh` |
| `M-c` types `ç` | the terminal isn't sending left Option as Alt — see Keys |
| Neovim won't start on a Mac that used to be owned | see below |

A Mac that had the owned set and is now a guest still has those files.
Neovim will not start with both `init.lua` and `init.vim`, and the
plugins it downloaded are still on disk:

```sh
rm ~/.config/nvim/init.lua ~/.config/nvim/lazy-lock.json ~/.config/nvim/after/plugin/keymaps.lua
rm -rf ~/.local/share/nvim/lazy
rm -f ~/.local/bin/check-configs
```

Its old `~/.zshenv` and `~/.zprofile` are harmless: they only add
Homebrew directories that exist, then read `~/.zshenv.local`. To drop
them, `mv ~/.zshenv.local ~/.zshenv && rm ~/.zprofile`.

## Layout

```
~/dotfiles/
├── bootstrap.sh    # the one verb
├── bin/            # check-configs
├── configs/        # tmux, zsh, nvim, vimrc, git, starship, ripgrep
├── lib/            # logging, install_file, the manifest, the overlay hook
├── tests/          # deploy into a throwaway HOME, inspect what lands
└── docs/           # architecture
```
