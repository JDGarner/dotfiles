#!/usr/bin/env bash
# verify_stack.sh — sanity-check a PR train.
#
# Usage:
#   verify_stack.sh <base> <branch1> <branch2> ... <branchN> [--orig <original-branch>]
#
# Confirms each rung is a proper descendant of the previous, prints the
# per-PR (incremental) diffstat each reviewer will see, and — if --orig is
# given — verifies the top of the stack reconstructs the original branch
# exactly (the critical "diff must be empty" check).

set -euo pipefail

orig=""
args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --orig) orig="$2"; shift 2 ;;
    *) args+=("$1"); shift ;;
  esac
done

if [[ ${#args[@]} -lt 2 ]]; then
  echo "Usage: verify_stack.sh <base> <branch1> ... <branchN> [--orig <original-branch>]" >&2
  exit 1
fi

base="${args[0]}"
branches=("${args[@]:1}")
prev="$base"
fail=0

echo "PR train rooted at: $base"
echo "============================================"
for b in "${branches[@]}"; do
  if ! git rev-parse --verify --quiet "$b" >/dev/null; then
    echo "  ✗ $b — branch does not exist"; fail=1; prev="$b"; continue
  fi
  # Ancestry: prev must be an ancestor of b (so b stacks on prev).
  if git merge-base --is-ancestor "$prev" "$b" 2>/dev/null; then
    anc="✓ stacks on $prev"
  else
    anc="✗ NOT a descendant of $prev (stack is broken here)"; fail=1
  fi
  stat=$(git diff --shortstat "$prev..$b" 2>/dev/null || echo "  (diff failed)")
  echo "  $b"
  echo "      base = $prev   [$anc]"
  echo "      incremental diff:${stat:-  (no changes)}"
  echo "--------------------------------------------"
  prev="$b"
done

top="${branches[-1]}"
if [[ -n "$orig" ]]; then
  if ! git rev-parse --verify --quiet "$orig" >/dev/null; then
    echo "✗ original branch '$orig' not found — cannot verify reconstruction"; fail=1
  else
    d=$(git diff "$orig..$top")
    if [[ -z "$d" ]]; then
      echo "✓ RECONSTRUCTION OK: top of stack ($top) is identical to original ($orig)."
    else
      echo "✗ RECONSTRUCTION MISMATCH: '$top' differs from original '$orig'."
      echo "  Missing/extra changes (these were dropped or added during the split):"
      git diff --stat "$orig..$top" | sed 's/^/    /'
      fail=1
    fi
  fi
fi

echo "============================================"
if [[ $fail -eq 0 ]]; then
  echo "All checks passed. Open PRs with each --base set to the branch above it."
else
  echo "One or more checks FAILED — fix before opening PRs."; exit 1
fi