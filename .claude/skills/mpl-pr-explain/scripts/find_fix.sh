#!/usr/bin/env bash
# Find every place the fix for a Matplotlib issue may live, without changing anything.
# Usage: find_fix.sh <issue-number> [repo-root]
# Prints one section per kind of location; an empty section means nothing found there.
set -u
N="${1:?usage: find_fix.sh <issue-number> [repo-root]}"
ROOT="${2:-/home/ubuntu/work/matplotlib}"
cd "$ROOT" || exit 2
P=Issue-search/patches

echo "== live working tree (branch: $(git branch --show-current))"
if [ -n "$(git diff --name-only)" ]; then
  git diff --stat | tail -n +1
  for f in "$P"/issue-*.patch; do
    [ -f "$f" ] || continue
    if git diff main | cmp -s - "$f"; then echo "   live edits == $f"; fi
  done
  git diff | grep -n -i -E "(gh|#) ?$N\b" | head -3 | sed 's/^/   mentions: /'
else
  echo "   (no tracked edits)"
fi

echo "== parked patch files"
found=0
for f in "$P"/issue-"$N".patch "$P"/issue-"$N"-commits; do
  [ -e "$f" ] && { echo "   $f"; found=1; }
done
[ "$found" = 0 ] && echo "   (none)"
grep -n "#$N" "$P"/README.md 2>/dev/null | sed 's/^/   README: /'
# The README table's 2nd column names the issue's branch, e.g. | #18530 ... | `fix-x` | ...
BR=$(grep -E "^\| #$N\b" "$P"/README.md 2>/dev/null | awk -F'|' '{print $3}' | tr -d ' `')
[ -n "$BR" ] && echo "   branch named in README: $BR"

echo "== worktrees"
git worktree list | while read -r path _sha br; do
  [ "$path" = "$ROOT" ] && continue
  hit=$(git -C "$path" diff 2>/dev/null | grep -c -i -E "(gh|#) ?$N\b")
  echo "   $path $br  (mentions of #$N in its diff: $hit)"
done

echo "== stashes mentioning the issue or a matching branch"
git stash list --format='%gd %s' | while read -r ref rest; do
  if echo "$rest" | grep -q -E "$N"; then echo "   $ref $rest (message)"; continue; fi
  if [ -n "$BR" ] && echo "$rest" | grep -q -E "on $BR:"; then echo "   $ref $rest (made on $BR)"; continue; fi
  if git stash show -p "$ref" 2>/dev/null | grep -q -i -E "(gh|#) ?$N\b"; then echo "   $ref $rest (diff mentions #$N)"; fi
done

echo "== branches whose commits or name mention the issue"
git log --all --format='%h %D | %s' -i --grep="#$N\b" --grep="gh[- ]$N\b" 2>/dev/null | head -10 | sed 's/^/   /'
git branch --list "*$N*" | sed 's/^/   name: /'
for b in $(git for-each-ref --format='%(refname:short)' refs/heads/keep refs/heads/fix-* 2>/dev/null); do
  if git diff main..."$b" 2>/dev/null | grep -q -i -E "(gh|#) ?$N\b"; then echo "   diff of $b mentions #$N"; fi
done
exit 0
