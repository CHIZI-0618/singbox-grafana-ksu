#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

if [ ! -e "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ]; then
  echo "- No Grafana or Prometheus runtime is installed"
  exit 0
fi

"$MODDIR/stop-services.sh" >/dev/null 2>&1 || true
safe_remove_tree "$RUNTIME_DIR"
safe_remove_tree "$PLUGIN_DIR"
echo "- Grafana and Prometheus runtime removed"
echo "- Persistent data, settings, plugins metadata, dashboards, and passwords remain in $STATE_DIR"
