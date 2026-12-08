#!/usr/bin/env bash
# tests/run-all.sh — discover and run every tests/critical/*.test.sh.
# Sequential: each test is <100ms, parallelism complicates output for
# no real win. Exits 0 only if every file exits 0.
#
# Tests assert behaviour, never source text:
# - install_file idempotency
# - config source/deploy drift (the manifest, and the checker that reads it)
# - every script parses, and none uses a bash-4-only construct
#
# Output convention: each test prints its own `N passed, M failed`
# line on exit; this runner just tallies how many test files failed
# and prints a single summary at the end.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
shopt -s nullglob

files=( "$SCRIPT_DIR"/critical/*.test.sh )
if (( ${#files[@]} == 0 )); then
  printf 'no test files found in %s/critical/\n' "$SCRIPT_DIR" >&2
  exit 1
fi

total_files=${#files[@]}
failed_files=0

for f in "${files[@]}"; do
  name="${f##*/}"
  printf '── %s ──\n' "$name"
  if "$f"; then
    :
  else
    failed_files=$((failed_files + 1))
  fi
  printf '\n'
done

printf '==== %d test file(s); %d failed ====\n' "$total_files" "$failed_files"
(( failed_files == 0 ))
