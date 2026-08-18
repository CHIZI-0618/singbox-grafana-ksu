#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

stop_pid "$GRAFANA_PID_FILE" "$GRAFANA_BIN"
stop_pid "$PROMETHEUS_PID_FILE" "$PROMETHEUS_BIN"
