#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

ensure_state || exit 1
LOCK_DIR="$STATE_DIR/.install-lock"
LOCK_PID="$LOCK_DIR/pid"
if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  if pid_running "$LOCK_PID" "$MODDIR/install-stack.sh"; then
    echo "! Another stack installation is already running" >&2
    exit 1
  fi
  safe_remove_file "$LOCK_PID"
  rmdir "$LOCK_DIR" 2>/dev/null || {
    echo "! Cannot clear stale installation lock" >&2
    exit 1
  }
  mkdir "$LOCK_DIR" || exit 1
fi
printf '%s\n' "$$" > "$LOCK_PID"
cleanup_lock() {
  safe_remove_file "$LOCK_PID" || true
  rmdir "$LOCK_DIR" 2>/dev/null || true
}
trap cleanup_lock EXIT HUP INT TERM

date '+%Y-%m-%d %H:%M:%S starting verified stack installation' | run_busybox tee -a "$LOG_DIR/install.log"
"$MODDIR/install-grafana.sh"
"$MODDIR/install-prometheus.sh"
"$MODDIR/install-grafana-prometheus.sh"
"$MODDIR/install-infinity.sh"
"$MODDIR/generate-config.sh"
date '+%Y-%m-%d %H:%M:%S stack installation complete' | run_busybox tee -a "$LOG_DIR/install.log"
