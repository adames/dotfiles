# Shared helpers. Source: `. "$DOTFILES_DIR/lib/common.sh"`

set -u

: "${DOTFILES_DIR:=$HOME/dotfiles}"
: "${CONFIGS_DIR:=$DOTFILES_DIR/configs}"

# Colour off when stdout isn't a tty or NO_COLOR is set
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'
  C_BLUE=$'\033[34m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_RED=$'\033[31m'
else
  C_RESET=''; C_BOLD=''; C_BLUE=''; C_GREEN=''; C_YELLOW=''; C_RED=''
fi

# Run log — every warn/err also appends here so the end-of-run summary can
# replay them without any call site having to opt in. It's a FILE, not an
# array, because a bootstrap may shell out to separate processes; an array
# would only ever collect the parent's own warnings. Exported, so children
# append to the same log. A caller that sources common.sh outside a
# bootstrap run (check-configs) gets one too and simply never prints a
# summary. Explicit XXXXXX template so CI's GNU mktemp accepts it too;
# PID-named fallback for an odd TMPDIR.
if [[ -z "${DOTFILES_RUN_LOG:-}" ]]; then
  DOTFILES_RUN_LOG="$(mktemp "${TMPDIR:-/tmp}/dotfiles-run.XXXXXX" 2>/dev/null \
                      || printf '%s/dotfiles-run.%s' "${TMPDIR:-/tmp}" "$$")"
  export DOTFILES_RUN_LOG
  : "${DOTFILES_RUN_START:=$SECONDS}"
  export DOTFILES_RUN_START
fi

section() { printf '\n%s==>%s %s\n' "$C_BOLD" "$C_RESET" "$*"; }

step() { printf '%s-->%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
ok()   { printf '%s[ok]%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%s[warn]%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2
         printf 'WARN\t%s\n' "$*" >> "$DOTFILES_RUN_LOG" 2>/dev/null || true; }
err()  { printf '%s[err]%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
         printf 'ERR\t%s\n' "$*" >> "$DOTFILES_RUN_LOG" 2>/dev/null || true; }

# note <msg> — a real finding that isn't a failure. Things like "kept the
# previous ~/.zshrc": burying that under [ok] is how it goes unread, but
# it isn't a warning either.
note() { printf '%s[note]%s %s\n' "$C_BLUE" "$C_RESET" "$*"
         printf 'NOTE\t%s\n' "$*" >> "$DOTFILES_RUN_LOG" 2>/dev/null || true; }

# phase <title> — auto-numbered section header, for a caller that runs
# several. The count comes from the phases array the caller iterates, so
# inserting, removing or reordering a phase never means renumbering.
PHASE_N=0
phase() {
  PHASE_N=$((PHASE_N + 1))
  section "Phase $PHASE_N/${PHASE_TOTAL:-?} · $*"
}

# run_summary — the closing block. Reads the run log, so it needs no
# cooperation from any step: whatever called warn/err/note shows up.
run_summary() {
  local warns errs notes elapsed
  # `grep -c` already prints 0 when nothing matches — it just exits 1 while
  # doing so. `|| true` swallows the status; `|| echo 0` would append a
  # second zero and feed "0\n0" into the arithmetic below.
  warns=$(grep -c '^WARN' "$DOTFILES_RUN_LOG" 2>/dev/null || true)
  errs=$(grep  -c '^ERR'  "$DOTFILES_RUN_LOG" 2>/dev/null || true)
  notes=$(grep -c '^NOTE' "$DOTFILES_RUN_LOG" 2>/dev/null || true)
  : "${warns:=0}" "${errs:=0}" "${notes:=0}"
  elapsed=$(( SECONDS - ${DOTFILES_RUN_START:-0} ))

  if (( errs > 0 )); then
    section "Finished with errors · ${elapsed}s"
  elif (( warns > 0 )); then
    section "Finished with warnings · ${elapsed}s"
  else
    section "All good · ${elapsed}s"
  fi
  printf '    %d error · %d warning · %d note\n' "$errs" "$warns" "$notes"

  # Replay the non-ok lines so a long scrollback doesn't hide them.
  if (( errs + warns + notes > 0 )); then
    printf '\n'
    local kind msg colour
    while IFS=$'\t' read -r kind msg; do
      case "$kind" in
        ERR)  colour="$C_RED" ;;
        WARN) colour="$C_YELLOW" ;;
        *)    colour="$C_BLUE" ;;
      esac
      printf '    %s%-6s%s %s\n' "$colour" "$(tr A-Z a-z <<<"$kind")" "$C_RESET" "$msg"
    done < "$DOTFILES_RUN_LOG"
  fi
  printf '\n'
}

have() { command -v "$1" >/dev/null 2>&1; }
# Interactive ⇔ stdin is a tty. stdin ONLY — gating on stdout too makes
# `./bootstrap.sh | tee log` go headless.
has_tty() { [[ -t 0 ]]; }

# ─── overlay ─────────────────────────────────────────────────────────────────
# This repo is the portable part: shell, multiplexer, editor, git. It
# installs nothing. A second repo — an overlay — can own the rest of a
# machine (packages, OS settings, more configs) and add its own files to
# the manifest below. It registers by writing its path to the stamp, so
# check-configs, run later with no environment, checks the same set.
#
# No overlay means a machine this repo is a guest on: it gets the
# near-empty set (see config_manifest) and deploys there never silently
# clobber (see install_file).
overlay_stamp() { printf '%s/.local/state/dotfiles/overlay' "$HOME"; }
overlay_dir() {
  local d
  d="$(cat "$(overlay_stamp)" 2>/dev/null || true)"
  if [[ -n "$d" && -f "$d/manifest" ]]; then printf '%s' "$d"; fi
}

# install_file <src> <dst> [mode] — byte-compare; no-op if identical.
# On a machine with no overlay, the first overwrite of a file someone
# else wrote keeps it as <dst>.pre-dotfiles — that file was theirs.
install_file() {
  local src="$1" dst="$2" mode="${3:-644}"
  [[ -f "$src" ]] || { warn "skip $dst (source missing: $src)"; return 0; }
  mkdir -p "$(dirname "$dst")"
  [[ -f "$dst" ]] && cmp -s "$src" "$dst" && return 0
  if [[ -f "$dst" && ! -e "$dst.pre-dotfiles" && -z "$(overlay_dir)" ]]; then
    cp -p "$dst" "$dst.pre-dotfiles"
    note "kept the previous ${dst/#$HOME/~} as ${dst/#$HOME/~}.pre-dotfiles"
  fi
  install -m "$mode" "$src" "$dst"
  ok "installed ${dst/#$HOME/~}"
}

# ─── the deploy manifest ─────────────────────────────────────────────────────
# One list of `src|dst[|mode]`, read by bootstrap (to deploy) and by
# bin/check-configs (to detect drift). One list can't drift from itself.
#
# Two sets. A guest machine (no overlay) gets the near-empty one: nothing
# that downloads code, sets PATH or lands in a bin directory — git, zsh,
# tmux, a plugin-free editor config, and two inert files that only matter
# if starship or ripgrep happen to be installed. An owned machine gets
# the rest: PATH, the full Neovim config (which fetches plugins) and
# check-configs, plus whatever the overlay lists.
config_manifest() {
  local line o
  o="$(overlay_dir)"
  for line in \
    "configs/gitconfig|.gitconfig" \
    "configs/zshrc|.zshrc" \
    "configs/tmux.conf|.tmux.conf" \
    "configs/starship.toml|.config/starship.toml" \
    "configs/ripgreprc|.ripgreprc"
  do
    printf '%s/%s\n' "$DOTFILES_DIR" "${line/|/|$HOME/}"
  done
  if [[ -z "$o" ]]; then
    for line in \
      "configs/vimrc|.vimrc" \
      "configs/vimrc|.config/nvim/init.vim"
    do
      printf '%s/%s\n' "$DOTFILES_DIR" "${line/|/|$HOME/}"
    done
    return 0
  fi
  for line in \
    "configs/zshenv|.zshenv" \
    "configs/zprofile|.zprofile" \
    "configs/nvim-init.lua|.config/nvim/init.lua" \
    "configs/nvim-lazy-lock.json|.config/nvim/lazy-lock.json" \
    "configs/nvim-keymaps.lua|.config/nvim/after/plugin/keymaps.lua" \
    "bin/check-configs|.local/bin/check-configs|755"
  do
    printf '%s/%s\n' "$DOTFILES_DIR" "${line/|/|$HOME/}"
  done
  # The overlay's own entries: its `manifest` file, in the same form —
  # src relative to the overlay, dst relative to $HOME. Data, not code.
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    printf '%s/%s\n' "$o" "${line/|/|$HOME/}"
  done < "$o/manifest"
}

# deploy_configs — every manifest entry, the overlay's included.
# install_file mkdir -p's each destination's parent.
deploy_configs() {
  local src dst mode
  while IFS='|' read -r src dst mode; do
    [[ -n "$src" ]] || continue
    install_file "$src" "$dst" "${mode:-644}"
  done < <(config_manifest)
  # Neovim refuses to start with both; init.lua here means a fuller
  # config was deployed to this machine before it became a guest.
  if [[ -z "$(overlay_dir)" && -e "$HOME/.config/nvim/init.lua" ]]; then
    warn "~/.config/nvim/init.lua conflicts with the plugin-free init.vim — remove it (README, Guest machines)"
  fi
  ensure_gitconfig_local
  seed_local "$HOME/.zshrc.local"  "$HOME/.zshrc.pre-dotfiles"
}

# seed_local <local> <displaced>... — the shell's version of the gitconfig
# move below: whatever the machine's own zsh files said (a managed PATH,
# brew shellenv, SDK init) keeps loading, from the .local file ours
# sources. Only when <local> doesn't exist yet, and only from files a
# deploy displaced.
seed_local() {
  local dst="$1" f have=""; shift
  [[ -e "$dst" ]] && return 0
  for f in "$@"; do [[ -f "$f" ]] && have="$have $f"; done
  [[ -n "$have" ]] || return 0
  # shellcheck disable=SC2086  # $have is a deliberate word list of paths
  cat $have > "$dst"
  warn "${dst/#$HOME/~} seeded from the previous zsh files — review it"
}

# ensure_gitconfig_local — ~/.gitconfig.local holds identity (untracked,
# [include]'d by configs/gitconfig). If deploying just displaced a
# gitconfig someone else wrote, that file becomes the local layer whole —
# identity, credential helpers, signing — rather than a stub.
ensure_gitconfig_local() {
  [[ -f "$HOME/.gitconfig.local" ]] && return 0
  if [[ -f "$HOME/.gitconfig.pre-dotfiles" ]]; then
    cp -p "$HOME/.gitconfig.pre-dotfiles" "$HOME/.gitconfig.local"
    ok "~/.gitconfig.local seeded from the previous ~/.gitconfig"
    return 0
  fi
  cat > "$HOME/.gitconfig.local" <<'EOF'
[user]
	email = you@example.com
	name = Your Name
EOF
  ok "created ~/.gitconfig.local stub — edit user.email / user.name"
}
