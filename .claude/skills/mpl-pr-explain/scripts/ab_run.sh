#!/usr/bin/env bash
# Run the same mpl-dev python command twice: WITH the live fix, then WITHOUT it.
# Only the fix's non-test source edits are reverted for the second run, so new tests
# still exist and can be shown failing. The fix is re-applied on exit (also on error
# or Ctrl-C) and checked byte-for-byte against a snapshot taken first.
#
# Usage: ab_run.sh <args for python...>
#   ab_run.sh /path/to/repro.py
#   ab_run.sh -m pytest -q -p no:cacheprovider lib/matplotlib/tests/test_x.py -k name
# Env: SNAP_DIR (default: a new temp dir) keeps the snapshot patches.
set -euo pipefail
ROOT=/home/ubuntu/work/matplotlib
ENV=/home/ubuntu/miniforge3/envs/mpl-dev
PY=$ENV/bin/python
export PATH=$ENV/bin:$PATH          # meson needs ninja on PATH to rebuild on import
cd "$ROOT"

SNAP=${SNAP_DIR:-$(mktemp -d)}
mkdir -p "$SNAP"
git diff > "$SNAP/live.patch"
[ -s "$SNAP/live.patch" ] || { echo "ab_run: no live (tracked) edits: nothing to compare" >&2; exit 2; }
# Source part of the fix = everything except tests and type stubs.
git diff -- . ':(exclude)**/tests/**' ':(exclude)*.pyi' > "$SNAP/src.patch"
[ -s "$SNAP/src.patch" ] || { echo "ab_run: the fix only touches tests/stubs" >&2; exit 2; }

restore() {
  if ! git apply --check "$SNAP/src.patch" 2>/dev/null; then
    : # already applied (we failed before reverting): nothing to re-apply
  else
    git apply "$SNAP/src.patch"
  fi
  if git diff | cmp -s - "$SNAP/live.patch"; then
    echo "ab_run: fix restored, identical to snapshot ($SNAP/live.patch)"
  else
    echo "ab_run: WARNING working tree differs from snapshot $SNAP/live.patch: check git diff" >&2
  fi
}
trap restore EXIT

echo "=================== WITH THE FIX ==================="
"$PY" "$@" || true
git apply -R "$SNAP/src.patch"
echo "================== WITHOUT THE FIX ================="
"$PY" "$@" || true
