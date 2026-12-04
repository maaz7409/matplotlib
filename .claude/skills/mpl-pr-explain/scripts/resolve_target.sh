#!/usr/bin/env bash
# Resolve a /mpl-pr-explain target that is NOT an issue number into one diff, read-only.
# Usage: resolve_target.sh <target> [out-dir]
#   target: live | current | wip           uncommitted working-tree edits
#           stash@{N}                      a stash
#           path/to/file.patch|.diff       a patch file
#           /path/of/a/worktree            that worktree's uncommitted edits
#           <branch or commit>             its commits since it left main (main...<ref>)
# With out-dir, the diff is written to <out-dir>/fix.patch.
# Prints: the kind, the diff stat, commit subjects, and any issue/PR numbers mentioned
# (so an issue can still be found even if the user did not name one).
set -u
T="${1:?usage: resolve_target.sh <target> [out-dir]}"
OUT="${2:-}"
ROOT=/home/ubuntu/work/matplotlib
cd "$ROOT" || exit 2
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT
LOG=""

case "$T" in
  live|current|wip)
    KIND="live working-tree edits on $(git branch --show-current)"
    git diff > "$TMP"
    NEW=$(git ls-files --others --exclude-standard -- lib src galleries doc/api doc/release)
    [ -n "$NEW" ] && echo "note: untracked files that may belong to the change (not in the diff): $NEW" ;;
  stash@\{*\})
    KIND="stash $T: $(git stash list --format='%gd %s' | grep -F "$T " | cut -d' ' -f2-)"
    git stash show -p --include-untracked "$T" > "$TMP" 2>/dev/null || git stash show -p "$T" > "$TMP"
    NEW=$(git ls-files --others --exclude-standard -- lib src galleries doc/api doc/release)
    [ -n "$NEW" ] && echo "note: untracked files in the tree that may belong to this stash: $NEW" ;;
  *.patch|*.diff)
    [ -f "$T" ] || { echo "no such patch file: $T" >&2; exit 3; }
    KIND="patch file $T"; cp "$T" "$TMP" ;;
  *)
    if [ -d "$T" ] && git worktree list --porcelain | grep -qx "worktree $(realpath "$T")"; then
      KIND="worktree $T ($(git -C "$T" branch --show-current))"
      git -C "$T" diff > "$TMP"
    elif git rev-parse --verify -q "$T^{commit}" >/dev/null; then
      KIND="commits on $T not on main ($(git rev-list --count main.."$T") ahead, $(git rev-list --count "$T"..main) behind)"
      git diff main..."$T" > "$TMP"
      LOG=$(git log --format='%h %s%n%b' main.."$T")
    else
      echo "cannot resolve target '$T': not live/stash/patch/worktree/branch/commit" >&2; exit 3
    fi ;;
esac

echo "== target: $KIND"
if [ ! -s "$TMP" ]; then echo "   (empty diff: nothing to explain)"; exit 4; fi
git apply --stat "$TMP" 2>/dev/null || grep -E '^\+\+\+ ' "$TMP"
[ -n "$LOG" ] && { echo "== commit messages"; printf '%s\n' "$LOG" | sed 's/^/   /'; }
echo "== issue/PR numbers mentioned in the diff or messages"
{ cat "$TMP"; echo "$LOG"; } | grep -o -i -E '(gh[- ]?|#)[0-9]{3,6}' | sort -u | sed 's/^/   /' || true
echo "== applies to main?"
WT=$(mktemp -d)
git worktree add -q --detach "$WT" main >/dev/null 2>&1 &&
  { if git -C "$WT" apply --check "$TMP" 2>/dev/null; then echo "   yes, cleanly";
    elif git -C "$WT" apply --check --3way "$TMP" 2>/dev/null; then echo "   only with --3way";
    else echo "   NO: needs a rebase onto main"; fi; }
git worktree remove --force "$WT" >/dev/null 2>&1
if [ -n "$OUT" ]; then mkdir -p "$OUT" && cp "$TMP" "$OUT/fix.patch" && echo "== diff saved to $OUT/fix.patch"; fi
exit 0
