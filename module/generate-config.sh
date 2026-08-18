#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

ensure_state || exit 1
ADMIN_PASSWORD=$(cat "$ADMIN_PASSWORD_FILE") || exit 1
if [ ! -s "$GRAFANA_SECRET_KEY_FILE" ]; then
  head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$GRAFANA_SECRET_KEY_FILE" || exit 1
  chmod 0600 "$GRAFANA_SECRET_KEY_FILE"
fi
SECRET_KEY=$(cat "$GRAFANA_SECRET_KEY_FILE") || exit 1
ORIGIN=$(api_origin)

tmp="$STATE_DIR/.grafana.ini.$$"
cat > "$tmp" <<EOF
[server]
protocol = http
http_addr = $GRAFANA_LISTEN_ADDR
http_port = $GRAFANA_PORT
domain = localhost
enforce_domain = false

[database]
type = sqlite3
wal = true

[security]
admin_user = admin
admin_password = $ADMIN_PASSWORD
secret_key = $SECRET_KEY
disable_gravatar = true

[users]
allow_sign_up = false

[analytics]
reporting_enabled = false
check_for_updates = false
check_for_plugin_updates = false

[plugins]
plugin_admin_enabled = false
preinstall_disabled = true
preinstall_auto_update = false

[log]
mode = console
level = info

[date_formats]
default_timezone = browser
EOF
chmod 0600 "$tmp" && mv "$tmp" "$GRAFANA_CONFIG" || exit 1

tmp="$STATE_DIR/.prometheus.yml.$$"
cat > "$tmp" <<EOF
global:
  scrape_interval: $PROMETHEUS_SCRAPE_INTERVAL
  evaluation_interval: 30s

scrape_configs:
  - job_name: sing-box
    scrape_interval: $PROMETHEUS_SCRAPE_INTERVAL
    metrics_path: $(yaml_quote "$SINGBOX_METRICS_PATH")
    authorization:
      type: Bearer
      credentials: $(yaml_quote "$SINGBOX_API_SECRET")
    static_configs:
      - targets: [$(yaml_quote "$SINGBOX_PROMETHEUS_TARGET")]
EOF
chmod 0600 "$tmp" && mv "$tmp" "$PROMETHEUS_CONFIG" || exit 1

tmp="$PROVISIONING_DIR/datasources/.singbox.yaml.$$"
cat > "$tmp" <<EOF
apiVersion: 1
prune: true
datasources:
  - name: sing-box Prometheus
    uid: singbox-prometheus
    type: prometheus
    access: proxy
    url: http://127.0.0.1:$PROMETHEUS_PORT
    isDefault: true
    editable: true
  - name: sing-box Infinity
    uid: singbox-infinity
    type: yesoreyeram-infinity-datasource
    access: proxy
    url: $(yaml_quote "$SINGBOX_API_URL")
    editable: true
    jsonData:
      auth_method: bearerToken
      allowedHosts:
        - $(yaml_quote "$ORIGIN")
    secureJsonData:
      bearerToken: $(yaml_quote "$SINGBOX_API_SECRET")
EOF
chmod 0600 "$tmp" && mv "$tmp" "$PROVISIONING_DIR/datasources/singbox.yaml" || exit 1

tmp="$PROVISIONING_DIR/dashboards/.singbox.yaml.$$"
cat > "$tmp" <<EOF
apiVersion: 1
providers:
  - name: sing-box observability
    orgId: 1
    folder: sing-box
    type: file
    disableDeletion: true
    allowUiUpdates: true
    updateIntervalSeconds: 30
    options:
      path: $GRAFANA_DASHBOARD_DIR
      foldersFromFilesStructure: false
EOF
chmod 0600 "$tmp" && mv "$tmp" "$PROVISIONING_DIR/dashboards/singbox.yaml" || exit 1

seed_marker="$STATE_DIR/.default-dashboard-seeded"
dashboard_found=false
for dashboard_file in "$GRAFANA_DASHBOARD_DIR"/*.json; do
  [ ! -L "$dashboard_file" ] || {
    echo "Refusing symbolic link in dashboard directory: $dashboard_file" >&2
    exit 1
  }
  [ -e "$dashboard_file" ] || continue
  [ -f "$dashboard_file" ] || {
    echo "Refusing non-file dashboard path: $dashboard_file" >&2
    exit 1
  }
  dashboard_found=true
done

if [ ! -e "$seed_marker" ]; then
  if [ "$dashboard_found" = false ]; then
    cp "$MODDIR/assets/dashboards/sing-box-observability.json" \
      "$GRAFANA_DASHBOARD_DIR/sing-box-observability.json" || exit 1
    chmod 0600 "$GRAFANA_DASHBOARD_DIR/sing-box-observability.json"
  fi

  tmp="$STATE_DIR/.default-dashboard-seeded.$$"
  printf '%s\n' 'Default dashboard seed completed; user dashboards are authoritative.' > "$tmp" || exit 1
  chmod 0600 "$tmp" && mv "$tmp" "$seed_marker" || exit 1
fi
echo "- Generated Grafana and Prometheus provisioning"
