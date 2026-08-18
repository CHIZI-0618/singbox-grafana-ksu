#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

TARGET_DIR="$PLUGIN_DIR/$GRAFANA_PROMETHEUS_PLUGIN_ID"
TARGET_BIN="$TARGET_DIR/gpx_grafana-prometheus-datasource_linux_arm64"
TEMP_DIR="$STATE_DIR/.grafana-prometheus-install-$GRAFANA_PROMETHEUS_PLUGIN_VERSION-$$"
ARCHIVE_PATH="$TEMP_DIR/$GRAFANA_PROMETHEUS_PLUGIN_ARCHIVE"
EXTRACT_DIR="$TEMP_DIR/extract"

cleanup() { safe_remove_tree "$TEMP_DIR" || true; }
trap cleanup EXIT HUP INT TERM

plugin_ready() {
  [ -f "$TARGET_DIR/plugin.json" ] || return 1
  [ -x "$TARGET_BIN" ] || return 1
  grep -Fq '"id": "prometheus"' "$TARGET_DIR/plugin.json" || return 1
  grep -Fq 'signatureType": "grafana' "$TARGET_DIR/MANIFEST.txt" 2>/dev/null || return 1
  grep -Fq "\"version\": \"$GRAFANA_PROMETHEUS_PLUGIN_VERSION\"" "$TARGET_DIR/plugin.json"
}

if plugin_ready; then
  echo "- Grafana Prometheus datasource $GRAFANA_PROMETHEUS_PLUGIN_VERSION is already installed"
  exit 0
fi

ensure_state || exit 1
free_space_ok 64 || exit 1
mkdir -p "$EXTRACT_DIR" || exit 1
echo "- Downloading Grafana-signed Prometheus datasource $GRAFANA_PROMETHEUS_PLUGIN_VERSION ARM64"
download_file "$GRAFANA_PROMETHEUS_PLUGIN_URL" "$ARCHIVE_PATH" || {
  echo "! Grafana Prometheus datasource download failed" >&2
  exit 1
}
verify_sha256 "$ARCHIVE_PATH" "$GRAFANA_PROMETHEUS_PLUGIN_SHA256" || exit 1
echo "- Grafana Prometheus datasource SHA-256 verified"

if run_busybox unzip -q "$ARCHIVE_PATH" -d "$EXTRACT_DIR"; then
  :
elif command -v unzip >/dev/null 2>&1; then
  unzip -q "$ARCHIVE_PATH" -d "$EXTRACT_DIR" || exit 1
else
  echo "! A busybox or system unzip command is required for the Grafana Prometheus datasource" >&2
  exit 1
fi

SOURCE_DIR="$EXTRACT_DIR/$GRAFANA_PROMETHEUS_PLUGIN_ID"
[ -f "$SOURCE_DIR/plugin.json" ] || exit 1
[ -f "$SOURCE_DIR/MANIFEST.txt" ] || exit 1
grep -Fq 'signatureType": "grafana' "$SOURCE_DIR/MANIFEST.txt" || {
  echo "! Grafana Prometheus datasource archive is missing a Grafana signature" >&2
  exit 1
}
safe_remove_tree "$TARGET_DIR"
mv "$SOURCE_DIR" "$TARGET_DIR" || exit 1
chmod 0700 "$TARGET_DIR"
chmod 0755 "$TARGET_BIN"
plugin_ready || {
  echo "! Installed Grafana Prometheus datasource failed validation" >&2
  exit 1
}
echo "- Installed signed Grafana Prometheus datasource $GRAFANA_PROMETHEUS_PLUGIN_VERSION"
