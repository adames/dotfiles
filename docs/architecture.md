# Architecture

Two layers. This repo is the base: terminal configs that are true on
every Mac. An overlay is a second repo that owns everything else about
a machine.

## The base

`bootstrap.sh` copies each file in `configs/` to its place in `$HOME`.
The list of what goes where is `config_manifest` in `lib/common.sh`.
`check-configs` reads the same list and reports every deployed file that
differs from its source.

Files are copied, not symlinked, so a program that rewrites its own
config cannot rewrite the repo. The cost is drift, which is what
`check-configs` is for.

## Overlays

An overlay adds packages, OS settings and configs that aren't true
everywhere. The contract is two files:

- `~/.local/state/dotfiles/overlay` holds the overlay's path. The
  overlay writes it.
- `<overlay>/manifest` lists extra files to deploy, one `src|dst[|mode]`
  per line: `src` relative to the overlay, `dst` relative to `$HOME`.

Once registered, the overlay's files are deployed and checked along with
the base's. The base knows nothing else about it. The overlay can source
`lib/common.sh` and run whatever it likes around the deploy.

### Mine

Private. It adds Homebrew, macOS defaults and a few more configs, behind
one command that keeps two laptops identical:

| | |
|---|---|
| `mac` | Is this Mac current? Changes nothing. |
| `mac sync` | Pull both repos, copy the configs out. |
| `mac upgrade` | Sync, then packages and macOS defaults. |

Change a config on one Mac, push, run `mac sync` on the other.

## Landmines

- **PATH is set in `.zshenv`, not `.zshrc`.** Only interactive shells
  read `.zshrc`, so scripts, editors and agents would otherwise get a
  different `node` and `python3` than the one you type. `.zprofile`
  re-applies it, because macOS reorders PATH in login shells.
- **Scripts must run on bash 3.2**, the version macOS ships. A test
  rejects anything newer.
- **Neovim reaches the network** on first start to fetch its plugins,
  pinned by a lockfile. Nothing else does.
