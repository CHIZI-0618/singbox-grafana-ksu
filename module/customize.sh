#!/system/bin/sh

if [ "$ARCH" != "arm64" ]; then
  abort "! This package only supports arm64-v8a devices (detected: $ARCH)"
fi

ui_print "- Installing sing-box observability stack for ARM64"
ui_print "- Persistent data: /data/adb/singbox-observability"

MODDIR="$MODPATH"
chmod 0755 \
  "$MODDIR/action.sh" \
  "$MODDIR/install-stack.sh" \
  "$MODDIR/install-grafana.sh" \
  "$MODDIR/install-prometheus.sh" \
  "$MODDIR/install-grafana-prometheus.sh" \
  "$MODDIR/install-infinity.sh" \
  "$MODDIR/generate-config.sh" \
  "$MODDIR/start-services.sh" \
  "$MODDIR/stop-services.sh" \
  "$MODDIR/service.sh" \
  "$MODDIR/uninstall.sh"

mkdir -p /data/adb/singbox-observability
if [ ! -f /data/adb/singbox-observability/settings.conf ]; then
  cp "$MODDIR/config/default-settings.conf" /data/adb/singbox-observability/settings.conf
  chmod 0600 /data/adb/singbox-observability/settings.conf
fi

if ! "$MODDIR/install-stack.sh"; then
  abort "! Verified stack installation failed; retry with the module Action button"
fi
ui_print "- Stack cores and signed datasource plugins installed"
ui_print "- Grafana URL: http://127.0.0.1:3000"
