#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

TARGET_DIR="$GRAFANA_HOME_DIR"
TARGET_BIN="$GRAFANA_BIN"
MARKER="$TARGET_DIR/.source-sha256"
TEMP_DIR="$STATE_DIR/.grafana-install-$GRAFANA_VERSION-$$"
ARCHIVE_PATH="$TEMP_DIR/$GRAFANA_ARCHIVE"
EXTRACT_DIR="$TEMP_DIR/extract"

cleanup() { safe_remove_tree "$TEMP_DIR" || true; }
trap cleanup EXIT HUP INT TERM

core_ready() {
  [ -x "$TARGET_BIN" ] || return 1
  [ "$(cat "$MARKER" 2>/dev/null)" = "$GRAFANA_SHA256" ] || return 1
  "$TARGET_BIN" server -v 2>&1 | grep -Fq "$GRAFANA_VERSION"
}

if core_ready; then
  echo "- Grafana $GRAFANA_VERSION is already installed"
  exit 0
fi

ensure_state || exit 1
free_space_ok "$MIN_FREE_SPACE_MB" || exit 1
mkdir -p "$EXTRACT_DIR" || exit 1
echo "- Downloading Grafana $GRAFANA_VERSION ARM64"
download_file "$GRAFANA_URL" "$ARCHIVE_PATH" || {
  echo "! Grafana download failed" >&2
  exit 1
}
verify_sha256 "$ARCHIVE_PATH" "$GRAFANA_SHA256" || exit 1
echo "- Grafana SHA-256 verified"

run_busybox tar -xzf "$ARCHIVE_PATH" -C "$EXTRACT_DIR" \
  "$GRAFANA_ARCHIVE_ROOT/bin" \
  "$GRAFANA_ARCHIVE_ROOT/conf" \
  "$GRAFANA_ARCHIVE_ROOT/public" \
  "$GRAFANA_ARCHIVE_ROOT/plugins-bundled" \
  "$GRAFANA_ARCHIVE_ROOT/tools/zoneinfo.zip" \
  "$GRAFANA_ARCHIVE_ROOT/LICENSE" \
  "$GRAFANA_ARCHIVE_ROOT/NOTICE.md" || {
    echo "! Grafana extraction failed" >&2
    exit 1
  }
[ -x "$EXTRACT_DIR/$GRAFANA_ARCHIVE_ROOT/bin/grafana" ] || exit 1
"$EXTRACT_DIR/$GRAFANA_ARCHIVE_ROOT/bin/grafana" server -v 2>&1 | grep -Fq "$GRAFANA_VERSION" || {
  echo "! Downloaded Grafana reported an unexpected version" >&2
  exit 1
}

safe_remove_tree "$TARGET_DIR"
mv "$EXTRACT_DIR/$GRAFANA_ARCHIVE_ROOT" "$TARGET_DIR" || exit 1
printf '%s\n' "$GRAFANA_SHA256" > "$MARKER"
chmod 0700 "$TARGET_DIR"
chmod 0755 "$TARGET_BIN"
echo "- Installed Grafana $GRAFANA_VERSION"
