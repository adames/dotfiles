#!/usr/bin/env bash
# The deploy manifest and the drift check that reads it.
#
# Asserts behaviour, not source text: deploy into a throwaway HOME and look
# at what lands. A test that a script *contains* a string passes while the
# thing it names is broken.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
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

# 1. Every source exists. A manifest entry pointing at a file that was
#    renamed or deleted deploys nothing and warns forever.
test_manifest_sources_exist() {
  local n=0 gone=0 src tmp
  tmp="$(mktemp -d)"
  while IFS='|' read -r src _; do
    [[ -n "$src" ]] || continue
    n=$((n + 1))
    [[ -f "$src" ]] || { echo "FAIL: source missing: ${src#"$REPO_ROOT"/}"; gone=$((gone + 1)); }
  done < <(HOME="$tmp" config_manifest)
  rm -rf "$tmp"

  # The floor is the coverage: a regression to a short hand-kept list is
  # what it catches.
  if (( n >= 10 && gone == 0 )); then
    echo "PASS: all $n manifest sources present"
    ((pass++))
  else
    echo "FAIL: manifest has $n entries, $gone missing (expected >= 10, 0)"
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

# 5. No overlay: the whole set lands, git works with no delta on PATH,
#    and identity gets a stub in the local layer rather than a guess.
test_no_overlay() {
  local tmp; tmp="$(mktemp -d)"
  ( HOME="$tmp" deploy_configs ) >/dev/null 2>&1

  local bad=""
  [[ -f "$tmp/.zshrc" && -f "$tmp/.tmux.conf" && -f "$tmp/.zshenv" ]] || bad="$bad shell files missing;"
  [[ -f "$tmp/.config/nvim/init.lua" ]] || bad="$bad nvim config missing;"
  [[ -x "$tmp/.local/bin/check-configs" ]] || bad="$bad check-configs not deployed;"
  cmp -s "$REPO_ROOT/configs/gitconfig" "$tmp/.gitconfig" || bad="$bad ~/.gitconfig not ours;"
  [[ -f "$tmp/.gitconfig.local" ]] || bad="$bad no ~/.gitconfig.local stub;"
  [[ "$(HOME="$tmp" PATH=/usr/bin:/bin git config core.pager)" == "" ]] || bad="$bad core.pager set;"
  rm -rf "$tmp"

  if [[ -z "$bad" ]]; then
    echo "PASS: with no overlay the whole set deploys"
    ((pass++))
  else
    echo "FAIL: no overlay:$bad"
    ((fail++))
  fi
}

# 6. An overlay: its manifest entries deploy alongside ours, comments and
#    blank lines in it are skipped, and its modes are applied.
test_overlay() {
  local tmp ov base with; tmp="$(mktemp -d)"; ov="$(mktemp -d)"
  base=$(HOME="$tmp" config_manifest | grep -c .)
  mkdir -p "$ov/configs" "$tmp/.local/state/dotfiles"
  echo "extra" > "$ov/configs/extra"
  printf '# a comment\n\nconfigs/extra|.config/extra/config\nconfigs/extra|.local/bin/extra|755\n' > "$ov/manifest"
  printf '%s' "$ov" > "$tmp/.local/state/dotfiles/overlay"
  with=$(HOME="$tmp" config_manifest | grep -c .)
  ( HOME="$tmp" deploy_configs ) >/dev/null 2>&1

  local bad=""
  (( with == base + 2 )) || bad="$bad manifest grew by $((with - base)), not 2;"
  cmp -s "$ov/configs/extra" "$tmp/.config/extra/config" || bad="$bad overlay file not deployed;"
  [[ -x "$tmp/.local/bin/extra" ]] || bad="$bad overlay mode not applied;"
  [[ -f "$tmp/.zshrc" ]] || bad="$bad our own set missing;"
  rm -rf "$tmp" "$ov"

  if [[ -z "$bad" ]]; then
    echo "PASS: an overlay's manifest deploys alongside ours"
    ((pass++))
  else
    echo "FAIL: overlay:$bad"
    ((fail++))
  fi
}

test_manifest_sources_exist
test_deploy_configs_deploys_manifest
test_no_overlay
test_overlay
test_checker_covers_manifest
test_checker_runs

echo ""
echo "$pass passed, $fail failed"
exit $((fail > 0 ? 1 : 0))
