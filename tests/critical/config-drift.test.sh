#!/usr/bin/env bash
# Critical test: the deploy manifest and the drift check that reads it.
#
# Asserts behaviour, not source text: deploy into a throwaway HOME and look
# at what lands. A test that a script *contains* a string passes while the
# thing it names is broken.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
DOCTOR="$REPO_ROOT/bin/ws-doctor"

pass=0; fail=0

echo "=== config-drift.test.sh ==="

DOTFILES_DIR="$REPO_ROOT"
. "$REPO_ROOT/lib/common.sh" 2>/dev/null || {
  echo "FAIL: cannot source lib/common.sh"
  echo ""
  echo "0 passed, 1 failed"
  exit 1
}

# 1. Every source in the manifest exists. A manifest entry pointing at a
#    file that was renamed or deleted deploys nothing and warns forever.
test_manifest_sources_exist() {
  local n=0 gone=0 src
  while IFS='|' read -r src _; do
    [[ -n "$src" ]] || continue
    n=$((n + 1))
    [[ -f "$src" ]] || { echo "FAIL: manifest source missing: ${src#"$REPO_ROOT"/}"; gone=$((gone + 1)); }
  done < <(config_manifest)

  # >= 10: the count is the coverage. A regression to a short hand-kept
  # list is what this floor catches.
  if (( n >= 10 && gone == 0 )); then
    echo "PASS: all $n manifest sources present"
    ((pass++))
  else
    echo "FAIL: manifest has $n entries ($gone missing sources; expected >= 10, 0 missing)"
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

# 3. ws-doctor reports on the whole manifest, not a subset of it.
test_doctor_covers_manifest() {
  if [[ ! -x "$DOCTOR" ]]; then
    echo "FAIL: ws-doctor missing or not executable"
    ((fail++))
    return
  fi
  local manifest_n doctor_n out
  manifest_n=$(config_manifest | grep -c .)
  out=$("$DOCTOR" 2>&1)
  # Every closing line carries "<total> configs" — "11 configs in sync",
  # "11 configs: 2 not deployed", "1 of 11 configs drifted" — so this reads
  # coverage whether the machine is clean, drifted, or (as on CI) has
  # nothing deployed at all.
  doctor_n=$(sed -nE 's/.*[^0-9]([0-9]+) configs.*/\1/p' <<<"$out" | tail -1)

  if [[ "$doctor_n" == "$manifest_n" ]] && (( manifest_n >= 10 )); then
    echo "PASS: ws-doctor covers all $doctor_n manifest entries"
    ((pass++))
  else
    echo "FAIL: ws-doctor covered '${doctor_n:-?}' of $manifest_n manifest entries"
    echo "$out" | sed 's/^/       /'
    ((fail++))
  fi
}

# 4. ws-doctor's own contract: --help works, and a run exits with the
#    drift count rather than crashing.
test_doctor_runs() {
  [[ -x "$DOCTOR" ]] || return

  if "$DOCTOR" --help 2>/dev/null | grep -q 'ws-doctor'; then
    echo "PASS: ws-doctor --help prints usage"
    ((pass++))
  else
    echo "FAIL: ws-doctor --help prints nothing useful"
    ((fail++))
  fi

  local out exit_code
  out=$("$DOCTOR" --quiet 2>&1); exit_code=$?
  # Exit code IS the drift count, so anything above the manifest size means
  # it died rather than counted.
  if (( exit_code <= $(config_manifest | grep -c .) )); then
    echo "PASS: ws-doctor --quiet exited $exit_code (drift count)"
    ((pass++))
  else
    echo "FAIL: ws-doctor --quiet exited $exit_code"
    echo "$out" | sed 's/^/       /'
    ((fail++))
  fi
}

# 5. A machine with no overlay (one this repo is a guest on): nothing but
#    the portable set lands, and a gitconfig someone else wrote survives
#    as the local layer instead of being clobbered.
test_guest_machine() {
  local tmp; tmp="$(mktemp -d)"
  printf '[user]\n\temail = me@elsewhere.example\n' > "$tmp/.gitconfig"
  printf 'registry=https://npm.elsewhere.example\n' > "$tmp/.npmrc"
  printf 'export MANAGED_TOOL=1\n' > "$tmp/.zshrc"
  ( HOME="$tmp" deploy_configs ) >/dev/null 2>&1

  local bad=""
  grep -q elsewhere.example "$tmp/.npmrc" 2>/dev/null || bad="$bad ~/.npmrc clobbered;"
  [[ -f "$tmp/.zshrc" ]] || bad="$bad portable files missing;"
  grep -q me@elsewhere.example "$tmp/.gitconfig.local" 2>/dev/null || bad="$bad git identity lost;"
  cmp -s "$REPO_ROOT/configs/gitconfig" "$tmp/.gitconfig" || bad="$bad ~/.gitconfig not ours;"
  grep -q MANAGED_TOOL "$tmp/.zshrc.local" 2>/dev/null || bad="$bad previous zshrc not carried into ~/.zshrc.local;"
  # git must work with no delta on PATH: the pager resolves to less.
  [[ "$(HOME="$tmp" PATH=/usr/bin:/bin git config core.pager)" == "" ]] || bad="$bad core.pager set;"
  rm -rf "$tmp"

  if [[ -z "$bad" ]]; then
    echo "PASS: a guest machine gets the portable set and keeps its own gitconfig"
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
  local base with
  base=$(HOME="$(mktemp -d)" config_manifest | grep -c .)
  with=$(HOME="$tmp" config_manifest | grep -c .)
  ( HOME="$tmp" deploy_configs ) >/dev/null 2>&1

  local bad=""
  (( with == base + 2 )) || bad="$bad manifest grew by $((with - base)), not 2;"
  cmp -s "$ov/configs/extra" "$tmp/.config/extra/config" || bad="$bad overlay file not deployed;"
  [[ -x "$tmp/.local/bin/extra" ]] || bad="$bad overlay mode not applied;"
  [[ -e "$tmp/.zshrc.pre-dotfiles" ]] && bad="$bad kept .pre-dotfiles on an owned machine;"
  rm -rf "$tmp" "$ov"

  if [[ -z "$bad" ]]; then
    echo "PASS: an overlay's manifest deploys alongside the portable set"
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
test_doctor_covers_manifest
test_doctor_runs

echo ""
echo "$pass passed, $fail failed"
exit $((fail > 0 ? 1 : 0))
