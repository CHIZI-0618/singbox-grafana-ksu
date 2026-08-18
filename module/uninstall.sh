#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

"$MODDIR/stop-services.sh" >/dev/null 2>&1 || true
rm -rf "$RUNTIME_DIR" "$PLUGIN_DIR"
echo "- Grafana and Prometheus runtime removed"
echo "- Persistent data, settings, plugins metadata, dashboards, and passwords remain in $STATE_DIR"
