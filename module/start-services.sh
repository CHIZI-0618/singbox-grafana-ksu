#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

ensure_state || exit 1
[ -x "$PROMETHEUS_BIN" ] || { echo "! Prometheus is not installed" >&2; exit 1; }
[ -x "$GRAFANA_BIN" ] || { echo "! Grafana is not installed" >&2; exit 1; }
[ -x "$PLUGIN_DIR/$GRAFANA_PROMETHEUS_PLUGIN_ID/gpx_grafana-prometheus-datasource_linux_arm64" ] || {
  echo "! Grafana Prometheus datasource plugin is not installed" >&2
  exit 1
}
[ -f "$PLUGIN_DIR/$INFINITY_PLUGIN_ID/plugin.json" ] || { echo "! Infinity plugin is not installed" >&2; exit 1; }

create_ca_bundle
if [ -s "$CA_BUNDLE" ]; then
  export SSL_CERT_FILE="$CA_BUNDLE"
fi
export ZONEINFO="$GRAFANA_HOME_DIR/tools/zoneinfo.zip"

rotate_log "$LOG_DIR/prometheus.log"
rotate_log "$LOG_DIR/grafana.log"
rotate_log "$LOG_DIR/install.log"

if ! pid_running "$PROMETHEUS_PID_FILE" "$PROMETHEUS_BIN"; then
  safe_remove_file "$PROMETHEUS_PID_FILE"
  "$PROMETHEUS_BIN" \
    --config.file="$PROMETHEUS_CONFIG" \
    --storage.tsdb.path="$PROMETHEUS_DATA" \
    --storage.tsdb.retention.time="$PROMETHEUS_RETENTION_TIME" \
    --storage.tsdb.retention.size="$PROMETHEUS_RETENTION_SIZE" \
    --storage.tsdb.wal-compression \
    --web.listen-address="127.0.0.1:$PROMETHEUS_PORT" \
    >> "$LOG_DIR/prometheus.log" 2>&1 &
  PROMETHEUS_PID=$!
  printf '%s\n' "$PROMETHEUS_PID" > "$PROMETHEUS_PID_FILE"
fi

if ! pid_running "$GRAFANA_PID_FILE" "$GRAFANA_BIN"; then
  safe_remove_file "$GRAFANA_PID_FILE"
  cd "$GRAFANA_HOME_DIR" || exit 1
  "$GRAFANA_BIN" server \
    --homepath="$GRAFANA_HOME_DIR" \
    --config="$GRAFANA_CONFIG" \
    cfg:default.paths.data="$GRAFANA_DATA" \
    cfg:default.paths.logs="$LOG_DIR" \
    cfg:default.paths.plugins="$PLUGIN_DIR" \
    cfg:default.paths.provisioning="$PROVISIONING_DIR" \
    >> "$LOG_DIR/grafana.log" 2>&1 &
  GRAFANA_PID=$!
  printf '%s\n' "$GRAFANA_PID" > "$GRAFANA_PID_FILE"
fi

wait_count=0
while [ "$wait_count" -lt 30 ]; do
  prometheus_ready=false
  grafana_ready=false
  http_ok "http://127.0.0.1:$PROMETHEUS_PORT/-/ready" && prometheus_ready=true
  http_ok "http://127.0.0.1:$GRAFANA_PORT/api/health" && grafana_ready=true
  if [ "$prometheus_ready" = true ] && [ "$grafana_ready" = true ]; then
    echo "- Prometheus and Grafana health checks passed"
    break
  fi
  sleep 1
  wait_count=$((wait_count + 1))
done

if [ "$prometheus_ready" != true ] || [ "$grafana_ready" != true ]; then
  echo "! Service health check failed; inspect $LOG_DIR" >&2
  exit 1
fi

if http_bearer_ok "$SINGBOX_API_URL/status" "$SINGBOX_API_SECRET"; then
  echo "- sing-box observability API is reachable"
else
  echo "- Warning: sing-box API is not reachable; Prometheus will report target down"
fi
exit 0
