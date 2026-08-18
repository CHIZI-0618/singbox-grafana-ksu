#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

ensure_state || exit 1
"$MODDIR/install-stack.sh" >> "$LOG_DIR/install.log" 2>&1
"$MODDIR/start-services.sh" >> "$LOG_DIR/install.log" 2>&1 || {
  echo "$(date '+%Y-%m-%d %H:%M:%S') stack failed to start" >> "$LOG_DIR/install.log"
  exit 1
}
