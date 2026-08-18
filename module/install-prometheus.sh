#!/system/bin/sh
set -e

MODDIR=${0%/*}
. "$MODDIR/common.sh"

TARGET_DIR="$PROMETHEUS_HOME_DIR"
TARGET_BIN="$PROMETHEUS_BIN"
MARKER="$TARGET_DIR/.source-sha256"
TEMP_DIR="$STATE_DIR/.prometheus-install-$PROMETHEUS_VERSION-$$"
ARCHIVE_PATH="$TEMP_DIR/$PROMETHEUS_ARCHIVE"
EXTRACT_DIR="$TEMP_DIR/extract"

cleanup() { rm -rf "$TEMP_DIR"; }
trap cleanup EXIT HUP INT TERM

core_ready() {
  [ -x "$TARGET_BIN" ] || return 1
  [ "$(cat "$MARKER" 2>/dev/null)" = "$PROMETHEUS_SHA256" ] || return 1
  "$TARGET_BIN" --version 2>&1 | grep -Fq "$PROMETHEUS_VERSION"
}

if core_ready; then
  echo "- Prometheus $PROMETHEUS_VERSION is already installed"
  exit 0
fi

ensure_state || exit 1
free_space_ok 384 || exit 1
mkdir -p "$EXTRACT_DIR" || exit 1
echo "- Downloading Prometheus $PROMETHEUS_VERSION ARM64"
download_file "$PROMETHEUS_URL" "$ARCHIVE_PATH" || {
  echo "! Prometheus download failed" >&2
  exit 1
}
verify_sha256 "$ARCHIVE_PATH" "$PROMETHEUS_SHA256" || exit 1
echo "- Prometheus SHA-256 verified"

run_busybox tar -xzf "$ARCHIVE_PATH" -C "$EXTRACT_DIR" \
  "$PROMETHEUS_ARCHIVE_ROOT/prometheus" \
  "$PROMETHEUS_ARCHIVE_ROOT/promtool" \
  "$PROMETHEUS_ARCHIVE_ROOT/consoles" \
  "$PROMETHEUS_ARCHIVE_ROOT/console_libraries" \
  "$PROMETHEUS_ARCHIVE_ROOT/LICENSE" \
  "$PROMETHEUS_ARCHIVE_ROOT/NOTICE" || {
    echo "! Prometheus extraction failed" >&2
    exit 1
  }
[ -x "$EXTRACT_DIR/$PROMETHEUS_ARCHIVE_ROOT/prometheus" ] || exit 1
"$EXTRACT_DIR/$PROMETHEUS_ARCHIVE_ROOT/prometheus" --version 2>&1 | grep -Fq "$PROMETHEUS_VERSION" || {
  echo "! Downloaded Prometheus reported an unexpected version" >&2
  exit 1
}

rm -rf "$TARGET_DIR"
mkdir -p "$RUNTIME_DIR"
mv "$EXTRACT_DIR/$PROMETHEUS_ARCHIVE_ROOT" "$TARGET_DIR" || exit 1
printf '%s\n' "$PROMETHEUS_SHA256" > "$MARKER"
chmod 0700 "$TARGET_DIR"
chmod 0755 "$TARGET_BIN" "$PROMTOOL_BIN"
echo "- Installed Prometheus $PROMETHEUS_VERSION"
