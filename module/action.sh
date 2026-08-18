#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

ensure_state || exit 1
echo "sing-box Observability Stack"
echo "State: $STATE_DIR"
echo "Grafana local: http://127.0.0.1:$GRAFANA_PORT"
echo "Grafana listen: $GRAFANA_LISTEN_ADDR:$GRAFANA_PORT"
echo "Prometheus: http://127.0.0.1:$PROMETHEUS_PORT"
echo "Admin password file: $ADMIN_PASSWORD_FILE"

case "$1" in
  start)
    "$MODDIR/generate-config.sh"
    "$MODDIR/start-services.sh"
    ;;
  stop)
    "$MODDIR/stop-services.sh"
    ;;
  install|repair)
    "$MODDIR/install-stack.sh" || exit 1
    "$MODDIR/stop-services.sh"
    "$MODDIR/start-services.sh"
    ;;
  status)
    if pid_running "$PROMETHEUS_PID_FILE" "$PROMETHEUS_BIN"; then echo "Prometheus process: running"; else echo "Prometheus process: stopped"; fi
    if pid_running "$GRAFANA_PID_FILE" "$GRAFANA_BIN"; then echo "Grafana process: running"; else echo "Grafana process: stopped"; fi
    if http_ok "http://127.0.0.1:$PROMETHEUS_PORT/-/ready"; then echo "Prometheus health: ready"; else echo "Prometheus health: not ready"; fi
    if http_ok "http://127.0.0.1:$GRAFANA_PORT/api/health"; then echo "Grafana health: ready"; else echo "Grafana health: not ready"; fi
    if http_bearer_ok "$SINGBOX_API_URL/status" "$SINGBOX_API_SECRET"; then echo "sing-box API: reachable"; else echo "sing-box API: unreachable"; fi
    ;;
  restart|"")
    "$MODDIR/generate-config.sh"
    "$MODDIR/stop-services.sh"
    "$MODDIR/start-services.sh"
    ;;
  *)
    echo "Usage: action.sh [status|start|restart|stop|install|repair]"
    exit 2
    ;;
esac
