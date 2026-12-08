#!/usr/bin/env bash
# Critical test: the deploy manifest and the drift check that reads it.
#
# Asserts behaviour, not source text: deploy into a throwaway HOME and look
# at what lands. A test that a script *contains* a string passes while the
# thing it names is broken.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
CHECKER="$REPO_ROOT/bin/check-configs"

pass=0; fail=0

echo "=== config-drift.test.sh ==="

DOTFILES_DIR="$REPO_ROOT"
. "$REPO_ROOT/lib/common.sh" 2>/dev/null || {
  echo "FAIL: cannot source lib/common.sh"
  echo ""
  echo "0 passed, 1 failed"
  exit 1
}

# owned_home — a throwaway HOME registered to an overlay with an empty
# manifest, so config_manifest prints the owned set. Echoes "home overlay".
owned_home() {
  local h o; h="$(mktemp -d)"; o="$(mktemp -d)"
  mkdir -p "$h/.local/state/dotfiles"
  : > "$o/manifest"
  printf '%s' "$o" > "$h/.local/state/dotfiles/overlay"
  printf '%s %s' "$h" "$o"
}

# 1. Every source in both sets exists. A manifest entry pointing at a
#    file that was renamed or deleted deploys nothing and warns forever.
test_manifest_sources_exist() {
  local guest=0 owned=0 gone=0 src h o tmp
  tmp="$(mktemp -d)"
  while IFS='|' read -r src _; do
    [[ -n "$src" ]] || continue
    guest=$((guest + 1))
    [[ -f "$src" ]] || { echo "FAIL: guest source missing: ${src#"$REPO_ROOT"/}"; gone=$((gone + 1)); }
  done < <(HOME="$tmp" config_manifest)
  read -r h o <<<"$(owned_home)"
  while IFS='|' read -r src _; do
    [[ -n "$src" ]] || continue
    owned=$((owned + 1))
    [[ -f "$src" ]] || { echo "FAIL: owned source missing: ${src#"$REPO_ROOT"/}"; gone=$((gone + 1)); }
  done < <(HOME="$h" config_manifest)
  rm -rf "$tmp" "$h" "$o"

  # The floors are the coverage: a regression to a short hand-kept list
  # is what they catch. Guest is small on purpose, but never empty.
  if (( guest >= 5 && owned >= 10 && owned > guest && gone == 0 )); then
    echo "PASS: all manifest sources present (guest $guest, owned $owned)"
    ((pass++))
  else
    echo "FAIL: manifest guest=$guest owned=$owned missing=$gone (expected >= 5, >= 10, 0)"
    ((fail++))
  fi
}

# 2. deploy_configs actually deploys the manifest — into a throwaway HOME,
#    so this is the real code path and not a grep for its name.
test_deploy_configs_deploys_manifest() {
  local tmp; tmp="$(mktemp -d)"
  local expected=0 landed=0 dst
  ( HOME="$tmp" deploy_configs ) >/dev/null 2>&1
  while IFS='|' read -r src dst _; do
    [[ -n "$src" ]] || continue
    expected=$((expected + 1))
    [[ -f "$dst" ]] && landed=$((landed + 1))
  done < <(HOME="$tmp" config_manifest)
  rm -rf "$tmp"

  if (( expected > 0 && landed == expected )); then
    echo "PASS: deploy_configs deployed $landed/$expected manifest entries"
    ((pass++))
  else
    echo "FAIL: deploy_configs deployed $landed/$expected manifest entries"
    ((fail++))
  fi
}

# 3. check-configs reports on the whole manifest, not a subset of it.
test_checker_covers_manifest() {
  if [[ ! -x "$CHECKER" ]]; then
    echo "FAIL: check-configs missing or not executable"
    ((fail++))
    return
  fi
  local manifest_n checked_n out
  manifest_n=$(config_manifest | grep -c .)
  out=$("$CHECKER" 2>&1)
  # Every closing line carries "<total> configs" — "7 configs in sync",
  # "7 configs: 2 not deployed", "1 of 7 configs drifted" — so this reads
  # coverage whether the machine is clean, drifted, or (as on CI) has
  # nothing deployed at all.
  checked_n=$(sed -nE 's/.*[^0-9]([0-9]+) configs.*/\1/p' <<<"$out" | tail -1)

  if [[ "$checked_n" == "$manifest_n" ]] && (( manifest_n >= 5 )); then
    echo "PASS: check-configs covers all $checked_n manifest entries"
    ((pass++))
  else
    echo "FAIL: check-configs covered '${checked_n:-?}' of $manifest_n manifest entries"
    echo "$out" | sed 's/^/       /'
    ((fail++))
  fi
}

# 4. the checker's own contract: --help works, and a run exits with the
#    drift count rather than crashing.
test_checker_runs() {
  [[ -x "$CHECKER" ]] || return

  if "$CHECKER" --help 2>/dev/null | grep -q 'check-configs'; then
    echo "PASS: check-configs --help prints usage"
    ((pass++))
  else
    echo "FAIL: check-configs --help prints nothing useful"
    ((fail++))
  fi

  local out exit_code
  out=$("$CHECKER" --quiet 2>&1); exit_code=$?
  # Exit code IS the drift count, so anything above the manifest size means
  # it died rather than counted.
  if (( exit_code <= $(config_manifest | grep -c .) )); then
    echo "PASS: check-configs --quiet exited $exit_code (drift count)"
    ((pass++))
  else
    echo "FAIL: check-configs --quiet exited $exit_code"
    echo "$out" | sed 's/^/       /'
    ((fail++))
  fi
}

# 5. A machine with no overlay (one this repo is a guest on): only the
#    near-empty set lands — nothing that sets PATH, fetches plugins or
#    sits in a bin directory — and a gitconfig someone else wrote survives
#    as the local layer instead of being clobbered.
test_guest_machine() {
  local tmp; tmp="$(mktemp -d)"
  printf '[user]\n\temail = me@elsewhere.example\n' > "$tmp/.gitconfig"
  printf 'registry=https://npm.elsewhere.example\n' > "$tmp/.npmrc"
  printf 'export MANAGED_TOOL=1\n' > "$tmp/.zshrc"
  ( HOME="$tmp" deploy_configs ) >/dev/null 2>&1

  local bad=""
  grep -q elsewhere.example "$tmp/.npmrc" 2>/dev/null || bad="$bad ~/.npmrc clobbered;"
  [[ -f "$tmp/.zshrc" && -f "$tmp/.tmux.conf" ]] || bad="$bad portable files missing;"
  cmp -s "$REPO_ROOT/configs/vimrc" "$tmp/.vimrc" || bad="$bad ~/.vimrc not deployed;"
  cmp -s "$REPO_ROOT/configs/vimrc" "$tmp/.config/nvim/init.vim" || bad="$bad nvim init.vim not deployed;"
  [[ -e "$tmp/.config/nvim/init.lua" ]] && bad="$bad plugin-fetching nvim config deployed;"
  [[ -e "$tmp/.zshenv" || -e "$tmp/.zprofile" ]] && bad="$bad PATH files deployed;"
  [[ -e "$tmp/.local/bin" ]] && bad="$bad something landed in ~/.local/bin;"
  grep -q me@elsewhere.example "$tmp/.gitconfig.local" 2>/dev/null || bad="$bad git identity lost;"
  cmp -s "$REPO_ROOT/configs/gitconfig" "$tmp/.gitconfig" || bad="$bad ~/.gitconfig not ours;"
  grep -q MANAGED_TOOL "$tmp/.zshrc.local" 2>/dev/null || bad="$bad previous zshrc not carried into ~/.zshrc.local;"
  # git must work with no delta on PATH: the pager resolves to less.
  [[ "$(HOME="$tmp" PATH=/usr/bin:/bin git config core.pager)" == "" ]] || bad="$bad core.pager set;"
  rm -rf "$tmp"

  if [[ -z "$bad" ]]; then
    echo "PASS: a guest machine gets the near-empty set and keeps its own gitconfig"
    ((pass++))
  else
    echo "FAIL: guest machine:$bad"
    ((fail++))
  fi
}

# 6. An overlay: its manifest entries deploy alongside ours, and — the
#    machine being owned — a replaced file is not kept as .pre-dotfiles.
test_overlay() {
  local tmp ov; tmp="$(mktemp -d)"; ov="$(mktemp -d)"
  mkdir -p "$ov/configs" "$tmp/.local/state/dotfiles"
  echo "extra" > "$ov/configs/extra"
  printf '# a comment\nconfigs/extra|.config/extra/config\nconfigs/extra|.local/bin/extra|755\n' > "$ov/manifest"
  printf '%s' "$ov" > "$tmp/.local/state/dotfiles/overlay"
  printf 'export OLD=1\n' > "$tmp/.zshrc"
  local base with bh bo
  read -r bh bo <<<"$(owned_home)"
  base=$(HOME="$bh" config_manifest | grep -c .)
  rm -rf "$bh" "$bo"
  with=$(HOME="$tmp" config_manifest | grep -c .)
  ( HOME="$tmp" deploy_configs ) >/dev/null 2>&1

  local bad=""
  (( with == base + 2 )) || bad="$bad manifest grew by $((with - base)), not 2;"
  cmp -s "$ov/configs/extra" "$tmp/.config/extra/config" || bad="$bad overlay file not deployed;"
  [[ -x "$tmp/.local/bin/extra" ]] || bad="$bad overlay mode not applied;"
  [[ -e "$tmp/.zshrc.pre-dotfiles" ]] && bad="$bad kept .pre-dotfiles on an owned machine;"
  [[ -f "$tmp/.config/nvim/init.lua" && -f "$tmp/.zshenv" && -x "$tmp/.local/bin/check-configs" ]] || bad="$bad owned set incomplete;"
  [[ -e "$tmp/.vimrc" || -e "$tmp/.config/nvim/init.vim" ]] && bad="$bad guest editor config on an owned machine;"
  rm -rf "$tmp" "$ov"

  if [[ -z "$bad" ]]; then
    echo "PASS: an owned machine gets the full set plus the overlay's manifest"
    ((pass++))
  else
    echo "FAIL: overlay:$bad"
    ((fail++))
  fi
}

test_manifest_sources_exist
test_deploy_configs_deploys_manifest
test_guest_machine
test_overlay
test_checker_covers_manifest
test_checker_runs

echo ""
echo "$pass passed, $fail failed"
exit $((fail > 0 ? 1 : 0))
