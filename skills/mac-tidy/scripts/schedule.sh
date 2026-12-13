#!/bin/bash
# Schedule tidy.sh weekly with launchd, the macOS scheduler.
#
#   schedule.sh install [--day N] [--hour H] [--full]
#       N: 0 or 7 = Sunday, 1 = Monday ... 6 = Saturday (default 0)
#       H: hour 0-23 (default 10). --full adds `mo clean`, which empties the Trash.
#   schedule.sh status      show whether it is loaded and the last run
#   schedule.sh run         run the scheduled job now
#   schedule.sh uninstall   remove the job and its copy of tidy.sh (logs stay)
#
# A Mac that is asleep at the set time runs the job when it wakes.
set -euo pipefail

LABEL="io.github.fas89.mac-tidy"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
HOME_DIR="$HOME/Library/Application Support/mac-tidy"
LOG_DIR="$HOME/Library/Logs/mac-tidy"
DOMAIN="gui/$(id -u)"
HERE="$(cd "$(dirname "$0")" && pwd)"

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; }

install() {
  local day=0 hour=10 full=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --day) day=${2:?}; shift 2 ;;
      --hour) hour=${2:?}; shift 2 ;;
      --full) full="<string>--full</string>"; shift ;;
      *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
  done
  case "$day" in [0-7]) ;; *) echo "--day must be 0-7" >&2; exit 2 ;; esac
  case "$hour" in [0-9]|1[0-9]|2[0-3]) ;; *) echo "--hour must be 0-23" >&2; exit 2 ;; esac

  # Copy the script: a plugin update or a moved checkout must not break the job.
  mkdir -p "$HOME_DIR" "$LOG_DIR" "$(dirname "$PLIST")"
  cp "$HERE/tidy.sh" "$HOME_DIR/tidy.sh"
  chmod 755 "$HOME_DIR/tidy.sh"

  cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$HOME_DIR/tidy.sh</string>
    $full
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Weekday</key><integer>$day</integer>
    <key>Hour</key><integer>$hour</integer>
    <key>Minute</key><integer>0</integer>
  </dict>
  <!-- tidy.sh writes its own run-*.log; launchd.log only catches errors from before that starts. -->
  <key>LowPriorityIO</key><true/>
  <key>Nice</key><integer>10</integer>
  <key>StandardOutPath</key><string>/dev/null</string>
  <key>StandardErrorPath</key><string>$LOG_DIR/launchd.log</string>
</dict>
</plist>
EOF
  plutil -lint "$PLIST" >/dev/null
  launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
  launchctl bootstrap "$DOMAIN" "$PLIST"
  local days=(Sunday Monday Tuesday Wednesday Thursday Friday Saturday Sunday)
  echo "Scheduled: every ${days[$day]} at $hour:00${full:+, with mo clean (empties the Trash)}."
  echo "Logs: $LOG_DIR"
}

status() {
  if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
    echo "loaded: $PLIST"
    launchctl print "$DOMAIN/$LABEL" | grep -E 'state =|last exit code' | sed 's/^[[:space:]]*/  /'
  else
    echo "not installed"
  fi
  # shellcheck disable=SC2012
  last=$(ls -1t "$LOG_DIR"/run-*.log 2>/dev/null | head -1 || true)
  [ -n "$last" ] && { echo "last run: $last"; tail -1 "$last"; }
  return 0
}

case "${1:-}" in
  install) shift; install "$@" ;;
  status) status ;;
  run) launchctl kickstart "$DOMAIN/$LABEL" && echo "started; see $LOG_DIR" ;;
  uninstall)
    launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
    rm -f "$PLIST" "$HOME_DIR/tidy.sh"
    rmdir "$HOME_DIR" 2>/dev/null || true
    echo "removed (logs kept in $LOG_DIR)" ;;
  *) usage; exit 2 ;;
esac
