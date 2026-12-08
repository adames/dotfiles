# dotfiles

[![lint](https://github.com/adames/dotfiles/actions/workflows/lint.yml/badge.svg)](https://github.com/adames/dotfiles/actions/workflows/lint.yml)

The terminal, the same on every Mac I sit at.

```
Ghostty → tmux (C-Space) → zsh (vi-mode, fzf, zoxide) → Neovim (Space leader)
```

Config files for git, zsh, tmux, Neovim, starship and ripgrep, one
script that copies them into place, and a check that they stayed there.
It installs no packages and changes no system setting. Every tool is
optional: a config whose program is missing does nothing.

```sh
git clone https://github.com/adames/dotfiles.git ~/dotfiles
~/dotfiles/bootstrap.sh
```

Re-run it any time; it is the only verb. `check-configs` reports any
deployed file that no longer matches the repo.

## Watch out

- **It overwrites.** `~/.zshrc`, `~/.gitconfig` and the rest are
  replaced with mine. Read before you run.
- **Edit `configs/`, never the deployed copy.** A fix made to
  `~/.zshrc` vanishes on the next run.
- **Machine-specific settings go in `.local` files.** Identity and
  credentials in `~/.gitconfig.local`, shell extras in `~/.zshrc.local`.
  They are untracked and read last.
- **Left Option must send Alt**, or `M-c` types `ç`. In Ghostty:
  `macos-option-as-alt = left`.

## Keys

The modifier sets the scope: bare keys are vim's, `C-Space` is tmux's,
`Space` is Neovim's leader. `C-Space ?` lists every tmux binding, and
every Neovim map carries a description.

## The rest of the machine

Packages, macOS settings and anything true of only some Macs live in a
separate repo, an overlay, that plugs into this one. Mine is private.
[docs/architecture.md](docs/architecture.md) covers how that works.
