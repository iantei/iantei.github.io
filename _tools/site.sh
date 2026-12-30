#!/usr/bin/env bash
# Snapshot timeline and rollback for iantei.github.io.
#
# Every snapshot is an annotated git tag named site-vN. A rollback never rewrites
# history: it adds a new commit on main whose files match the chosen snapshot, so
# you can always roll forward again the same way. Everything in _tools/ is kept
# as it is now (it is not published by GitHub Pages).
#
#   _tools/site.sh list                 Snapshot timeline; marks the one that is live
#   _tools/site.sh preview <snapshot>   Serve a snapshot at http://127.0.0.1:8791 to check it
#   _tools/site.sh snapshot "<note>"    Tag the current commit as the next snapshot and push the tag
#   _tools/site.sh rollback <snapshot>  Make the live site match <snapshot> (asks before pushing)
#   _tools/site.sh status               Which snapshot is live, and the latest GitHub Pages build

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"
PREFIX="site-v"
PORT="${PORT:-8791}"
KEEP=':(exclude)_tools'

die() { echo "error: $*" >&2; exit 1; }

usage() { awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "${BASH_SOURCE[0]}"; }

require_clean() {
  [ -z "$(git status --porcelain --untracked-files=no)" ] ||
    die "you have uncommitted changes; commit or stash them first"
}

require_snapshot() {
  [ -n "${1:-}" ] || die "name a snapshot (see: _tools/site.sh list)"
  git rev-parse -q --verify "refs/tags/$1^{commit}" >/dev/null ||
    die "no snapshot named '$1' (see: _tools/site.sh list)"
}

snapshots() { git tag -l "${PREFIX}*" --sort=v:refname; }

# Prints the snapshot whose files match origin/main (ignoring _tools/), if any.
live_snapshot() {
  local t
  for t in $(snapshots); do
    if git diff --quiet "$t" origin/main -- . "$KEEP" 2>/dev/null; then echo "$t"; fi
  done | tail -1
}

cmd_list() {
  git fetch -q --tags origin main 2>/dev/null || echo "(offline: showing local snapshots)"
  local live t
  live="$(live_snapshot)"
  printf '%-10s %-11s %-8s %s\n' SNAPSHOT DATE COMMIT NOTE
  for t in $(snapshots); do
    printf '%-10s %-11s %-8s %s%s\n' "$t" \
      "$(git for-each-ref --format='%(creatordate:short)' "refs/tags/$t")" \
      "$(git rev-parse --short "$t^{commit}")" \
      "$(git for-each-ref --format='%(contents:subject)' "refs/tags/$t")" \
      "$([ "$t" = "$live" ] && echo '   <- live')"
  done
}

cmd_preview() {
  require_snapshot "${1:-}"
  local dir
  dir="$(mktemp -d "${TMPDIR:-/tmp}/site-preview.XXXXXX")"
  git archive "$1" | tar -x -C "$dir"
  echo "Previewing $1 at http://127.0.0.1:$PORT/   (Ctrl-C to stop)"
  ( sleep 1; open "http://127.0.0.1:$PORT/" >/dev/null 2>&1 || true ) &
  cd "$dir" && exec python3 -m http.server "$PORT" --bind 127.0.0.1
}

cmd_snapshot() {
  local note="${1:-}"
  [ -n "$note" ] || die 'describe the snapshot: _tools/site.sh snapshot "what changed"'
  require_clean
  local last next
  last="$(snapshots | sed "s/^$PREFIX//" | grep -E '^[0-9]+$' | sort -n | tail -1)"
  next="$PREFIX$(( ${last:--1} + 1 ))"
  git tag -a "$next" -m "$note" HEAD
  git push -q origin "$next"
  echo "Saved $(git rev-parse --short HEAD) as $next: $note"
}

cmd_rollback() {
  require_snapshot "${1:-}"
  local target="$1"
  require_clean
  [ "$(git symbolic-ref --short HEAD)" = "main" ] || die "switch to main first: git switch main"
  git fetch -q origin main --tags
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] ||
    die "your main is not the same as GitHub's; run: git pull --ff-only"
  if git diff --quiet HEAD "$target" -- . "$KEEP"; then
    echo "The live site already matches $target. Nothing to do."; return 0
  fi
  echo "Rolling back to $target ($(git for-each-ref --format='%(contents:subject)' "refs/tags/$target"))"
  echo "These files will change:"
  git diff --stat HEAD "$target" -- . "$KEEP"
  local from; from="$(live_snapshot)"
  read -r -p "Publish this to iantei.github.io now? [y/N] " answer
  case "$answer" in y|Y|yes|YES) ;; *) echo "Cancelled. Nothing changed."; return 0 ;; esac
  git restore --source="$target" --staged --worktree -- . "$KEEP"
  git commit -q -m "Roll back site to $target" \
    -m "Restores every file outside _tools/ to snapshot $target ($(git rev-parse --short "$target^{commit}"))."
  git push -q origin main
  echo "Done: main is now $(git rev-parse --short HEAD) and matches $target."
  echo "GitHub Pages usually updates within a minute or two (check: _tools/site.sh status)."
  [ -n "$from" ] && echo "To undo: _tools/site.sh rollback $from"
  return 0
}

cmd_status() {
  git fetch -q --tags origin main 2>/dev/null || true
  local live; live="$(live_snapshot)"
  echo "Live commit:   $(git rev-parse --short origin/main) $(git log -1 --format=%s origin/main)"
  echo "Matches:       ${live:-no snapshot (changes since the last snapshot)}"
  if command -v gh >/dev/null 2>&1; then
    gh api repos/iantei/iantei.github.io/pages/builds/latest \
      --jq '"Pages build:   \(.status) at \(.updated_at) for \(.commit[0:7])"' 2>/dev/null ||
      echo "Pages build:   (could not reach GitHub)"
  fi
}

case "${1:-}" in
  list)     cmd_list ;;
  preview)  cmd_preview "${2:-}" ;;
  snapshot) cmd_snapshot "${2:-}" ;;
  rollback) cmd_rollback "${2:-}" ;;
  status)   cmd_status ;;
  *)        usage ;;
esac
