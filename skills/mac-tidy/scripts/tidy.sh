#!/bin/bash
# mac-tidy: reclaim disk space on a Mac with tools that already know how.
#
# Default run (safe to schedule): prune caches with each tool's own command,
# then ask Mole (https://github.com/tw93/Mole) what more it could free, and
# report. Nothing here deletes your files or empties the Trash.
#
#   tidy.sh            prune caches, preview Mole, notify
#   tidy.sh --dry-run  only show what would run
#   tidy.sh --full     also run `mo clean`, which EMPTIES THE TRASH
#
# Works with the bash 3.2 that ships with macOS. Every step is optional:
# a tool that is not installed is skipped.
set -uo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.cargo/bin:/usr/bin:/bin:/usr/sbin:/sbin"

DRY=false
FULL=false
NOTIFY=true
for arg in "$@"; do
  case "$arg" in
    -n|--dry-run) DRY=true ;;
    --full) FULL=true ;;
    --no-notify) NOTIFY=false ;;
    -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg (try --help)" >&2; exit 2 ;;
  esac
done

LOG_DIR="$HOME/Library/Logs/mac-tidy"
mkdir -p "$LOG_DIR"
LOCK="$LOG_DIR/.lock"
if ! mkdir "$LOCK" 2>/dev/null; then
  # A lock left by a killed run is stale once its PID is gone.
  if [ -f "$LOCK/pid" ] && kill -0 "$(cat "$LOCK/pid")" 2>/dev/null; then
    echo "mac-tidy is already running (pid $(cat "$LOCK/pid"))"; exit 0
  fi
  rm -rf "$LOCK" && mkdir "$LOCK" || exit 1
fi
echo $$ > "$LOCK/pid"
trap 'rm -rf "$LOCK"' EXIT

# Each real run keeps its own log; the last 12 are kept.
if ! $DRY; then
  exec > >(tee -a "$LOG_DIR/run-$(date +%Y%m%d-%H%M%S).log") 2>&1
fi

free_kb() { df -k "$HOME" | awk 'NR==2 {print $4}'; }
human() { awk -v kb="$1" 'BEGIN { s="KB MB GB TB"; split(s,u," "); i=1; v=kb; if (v<0) {v=-v; neg="-"}; while (v>=1024 && i<4) {v/=1024; i++}; printf "%s%.1f %s", neg, v, u[i] }'; }
have() { command -v "$1" >/dev/null 2>&1; }

# Run a command, killing it after $1 seconds. macOS has no `timeout`.
with_timeout() {
  local secs=$1; shift
  "$@" & local pid=$!
  # The watcher writes nowhere, and its sleep is killed with it: a stray sleep
  # holding stdout open would keep a caller's pipe (or tee) waiting.
  ( sleep "$secs"; kill "$pid" 2>/dev/null ) >/dev/null 2>&1 & local watcher=$!
  wait "$pid"; local rc=$?
  pkill -P "$watcher" 2>/dev/null; kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null
  return $rc
}

failed=()
step() {
  local name=$1; shift
  if $DRY; then echo "  would run: $*"; return; fi
  echo "-- $name: $*"
  with_timeout 900 "$@" || failed+=("$name")
}

echo "mac-tidy $(date '+%Y-%m-%d %H:%M') $($DRY && echo '(dry run)')"
before=$(free_kb)
echo "free: $(human "$before")"

# 1. Package caches, pruned by the tool that owns them. Each keeps what is in use.
have brew && step homebrew brew cleanup --prune=30
have uv   && step uv uv cache prune
have npm  && step npm npm cache verify
have pnpm && step pnpm pnpm store prune

# 2. Docker: only dangling images and build cache unused for 7 days. Never volumes.
if have docker && with_timeout 15 docker info >/dev/null 2>&1; then
  step docker-build-cache docker builder prune -f --filter until=168h
  step docker-dangling-images docker image prune -f
fi

# 3. Mole: always preview; clean only with --full.
mole_line=""
if have mo; then
  preview="$LOG_DIR/mole-preview.txt"
  with_timeout 600 mo clean --dry-run </dev/null >"$preview" 2>&1
  mole_line=$(sed $'s/\x1b\\[[0-9;]*m//g' "$preview" | grep -m1 'Potential space' | sed 's/^ *//')
  echo "mole preview: ${mole_line:-no estimate} (full list: $preview)"
  if $FULL; then step mole mo clean </dev/null; fi
else
  echo "mole not installed: brew install mole"
fi

after=$(free_kb)
gain=$((after - before))
if $DRY; then
  summary="Dry run: nothing changed. $(human "$after") free."
elif [ "$gain" -gt 0 ]; then
  summary="Freed $(human "$gain"), $(human "$after") free."
else
  summary="Nothing to prune this week, $(human "$after") free."
fi
[ -n "$mole_line" ] && ! $FULL && summary="$summary Mole could free more (${mole_line#Potential space: }): run mo clean."
[ ${#failed[@]} -gt 0 ] && summary="$summary Failed: ${failed[*]}."
echo "$summary"

if $NOTIFY && ! $DRY; then
  osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title "mac-tidy"' -e 'end run' "$summary" >/dev/null 2>&1 || true
fi

# Keep the last 12 run logs. The names are ours (run-<timestamp>.log), so ls is safe.
# shellcheck disable=SC2012
ls -1t "$LOG_DIR"/run-*.log 2>/dev/null | tail -n +13 | while IFS= read -r old; do rm -f "$old"; done
[ ${#failed[@]} -eq 0 ]
