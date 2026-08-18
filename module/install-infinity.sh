#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

TARGET_DIR="$PLUGIN_DIR/$INFINITY_PLUGIN_ID"
TEMP_DIR="$STATE_DIR/.infinity-install-$INFINITY_VERSION-$$"
ARCHIVE_PATH="$TEMP_DIR/$INFINITY_ARCHIVE"
EXTRACT_DIR="$TEMP_DIR/extract"

cleanup() { safe_remove_tree "$TEMP_DIR" || true; }
trap cleanup EXIT HUP INT TERM

plugin_ready() {
  [ -f "$TARGET_DIR/plugin.json" ] || return 1
  grep -Fq '"id": "yesoreyeram-infinity-datasource"' "$TARGET_DIR/plugin.json" || return 1
  grep -Fq 'signatureType": "grafana' "$TARGET_DIR/MANIFEST.txt" 2>/dev/null || return 1
  grep -Fq "\"version\": \"$INFINITY_VERSION\"" "$TARGET_DIR/plugin.json"
}

if plugin_ready; then
  echo "- Infinity datasource $INFINITY_VERSION is already installed"
  exit 0
fi

ensure_state || exit 1
free_space_ok 128 || exit 1
mkdir -p "$EXTRACT_DIR" || exit 1
echo "- Downloading Grafana-signed Infinity $INFINITY_VERSION ARM64"
download_file "$INFINITY_URL" "$ARCHIVE_PATH" || {
  echo "! Infinity download failed" >&2
  exit 1
}
verify_sha256 "$ARCHIVE_PATH" "$INFINITY_SHA256" || exit 1
echo "- Infinity archive SHA-256 verified"

if run_busybox unzip -q "$ARCHIVE_PATH" -d "$EXTRACT_DIR"; then
  :
elif command -v unzip >/dev/null 2>&1; then
  unzip -q "$ARCHIVE_PATH" -d "$EXTRACT_DIR" || exit 1
else
  echo "! A busybox or system unzip command is required for Infinity" >&2
  exit 1
fi

SOURCE_DIR="$EXTRACT_DIR/$INFINITY_PLUGIN_ID"
[ -f "$SOURCE_DIR/plugin.json" ] || exit 1
[ -f "$SOURCE_DIR/MANIFEST.txt" ] || exit 1
grep -Fq 'signatureType": "grafana' "$SOURCE_DIR/MANIFEST.txt" || {
  echo "! Infinity archive is missing a Grafana signature" >&2
  exit 1
}
safe_remove_tree "$TARGET_DIR"
mv "$SOURCE_DIR" "$TARGET_DIR" || exit 1
chmod 0700 "$TARGET_DIR"
chmod 0755 "$TARGET_DIR/gpx_infinity_linux_arm64"
plugin_ready || {
  echo "! Installed Infinity plugin failed validation" >&2
  exit 1
}
echo "- Installed signed Infinity datasource $INFINITY_VERSION"
