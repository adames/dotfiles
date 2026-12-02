#!/usr/bin/env bash
# bootstrap.sh — the one verb: deploy configs/ into $HOME. Idempotent.
# Installs nothing and needs no sudo. Env: NO_COLOR=1.

set -euo pipefail

if [[ "$(uname -s)" != Darwin ]]; then
  printf '[err] macOS only\n' >&2
  exit 1
fi

# Default to the repo this script lives in, so a clone outside ~/dotfiles
# still finds itself; explicit DOTFILES_DIR wins.
DOTFILES_DIR="${DOTFILES_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
. "$DOTFILES_DIR/lib/common.sh"

section "dotfiles"
deploy_configs
run_summary
