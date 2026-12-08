# Architecture

The terminal is where the work happens, so it is fully specified here —
prefix, leader, every binding — and the same hands work on every Mac
without thinking. Everything else about a machine is somebody else's
job: this repo installs nothing.

The README says what it does. This says why.

## Stack

```
Ghostty → tmux (C-Space) → zsh (vi-mode) → Neovim (Space leader)
```

Stock keyboard, nothing needing an Accessibility grant. The modifier
sets the scope — bare `h` moves the vim cursor, `C-Space h` moves the
tmux pane. tmux bindings carry `-N` notes (`C-Space ?` lists them);
nvim's carry `desc`. The full table is in the README.

| tmux choice | Why |
|---|---|
| `C-Space C-Space` sends a literal `C-Space` | the prefix would otherwise swallow it from an inner program |
| no `Option/M-*` bindings | they collide with the terminal's left-Alt bytes |
| `escape-time 10` | ESC sequences arrive whole without making nvim's Esc laggy |
| `set-clipboard on` | copy-mode yanks reach the system clipboard via OSC 52 |

Two language servers, for reading code: pyright and `tsc --lsp`
(TypeScript 7's native server). nvim gates each on its binary, and
treesitter on `tree-sitter`, so a Mac missing one degrades to plain
editing instead of erroring on every buffer.

## Nothing assumed

Every file is inert without its program, and every program is optional:

- **git** — settings only. Identity lives in `~/.gitconfig.local`,
  included last, so it, credential helpers and signing win. delta sits
  in a separate include git skips when absent.
- **zsh** — vi-mode, history, aliases. Each tool hook checks for its
  binary first, so stock zsh is enough.
- **tmux, starship, ripgrep** — config files read only by those tools.
- **Neovim** — clones its plugin manager and plugins on first start,
  pinned by `lazy-lock.json`. The one part that reaches the network.

## Overlays

An overlay is a second repo that owns the rest of a machine — packages,
OS settings, configs that aren't true everywhere. The contract is two
files:

- `~/.local/state/dotfiles/overlay` holds the overlay's path. The
  overlay writes it.
- `<overlay>/manifest` lists extra files to deploy, one `src|dst[|mode]`
  per line — `src` relative to the overlay, `dst` relative to `$HOME`.
  It is data, not code.

`config_manifest` in `lib/common.sh` appends those entries to its own,
so `bootstrap.sh` deploys both and `check-configs` checks both.

The overlay sources `lib/common.sh` for logging, `install_file` and
`deploy_configs`, and runs whatever else it likes around them. Mine
wraps them in one command, `mac`: a report that changes nothing, a sync
that pulls both repos and deploys, and an upgrade that adds packages and
macOS defaults. Nothing here knows that; the contract is the two files.

## Copies, and a check

Configs are copied into `$HOME`, not symlinked. A symlink would make an
edit to `~/.zshrc` an edit to the repo, which sounds convenient until a
program rewrites its own config: the editor's plugin lockfile, a tool's
settings. With copies the repo changes only when someone edits it on
purpose.

The price is that the two can disagree. Patch the deployed copy and the
next run reverts it; patch `configs/` and forget to run, and the machine
stays on the old one. Neither says a word, so `check-configs` does: it
walks the manifest and compares every pair, and exits with the number
that differ.

It reads `config_manifest`, the same function `deploy_configs` reads.
There is no second list to keep in step.

## PATH lives in .zshenv, and why .zprofile exists

`.zshrc` is read by interactive shells and nothing else. With PATH set
only there, `node` is one major when typed and another everywhere else —
scripts, editor subprocesses, and the non-interactive shells agents build
in. Reviewing on one runtime while the agent builds on another is an
invisible bug generator: both shells report success.

So PATH lives in `configs/zshenv`, which every zsh reads. That alone is
not enough:

| Shell | .zshenv only | + .zprofile |
|---|---|---|
| `zsh -c` | brew's node / python | brew's node / python |
| `zsh -i -c` | brew's node / python | brew's node / python |
| `zsh -l -c` (login) | **system python 3.9** | brew's node / python |

The login row is Apple's `path_helper`, run from `/etc/zprofile`, which
puts the system directories first. Terminals open login shells, so this
is the common case. `configs/zprofile` re-sources `.zshenv` after it;
`typeset -U PATH` keeps that idempotent.

## bash 3.2 is the floor

macOS ships bash 3.2 and always will (bash went GPLv3 at 4.0).
`tests/script-syntax.test.sh` fails on bash-4-only constructs,
so the floor is enforced rather than remembered.

## Who owns what

| Concern | Owner |
|---|---|
| Terminal keys | `configs/tmux.conf`, `zshrc`, `nvim-init.lua`, `nvim-keymaps.lua` — nothing set by hand in an app |
| What gets deployed where | `config_manifest` in `lib/common.sh`, plus the overlay's `manifest` |
| Machine-specific settings | the untracked `.local` files |
| Packages, OS settings | an overlay |
| Health check | `bin/check-configs` — deployed files against their sources |
| Run output | `lib/common.sh` — graded lines, `run_summary` |
