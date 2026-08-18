#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BUILD="$ROOT/build"
VERSION=$(sed -n 's/^version=//p' "$ROOT/module.prop")
OUTPUT="$BUILD/singbox-observability-stack-$VERSION.zip"
DASHBOARD="$BUILD/stage/assets/dashboards/sing-box-observability.json"

for command_name in jq unzip sha256sum; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "Missing validation dependency: $command_name" >&2
    exit 1
  }
done

find "$ROOT/module" -type f -name '*.sh' -exec /bin/sh -n {} \;
/bin/sh -n "$ROOT/module/core.conf"
(
  . "$ROOT/module/core.conf"
  test "$INFINITY_URL" = 'https://grafana.com/api/plugins/yesoreyeram-infinity-datasource/versions/4.0.0/download?os=linux&arch=arm64'
)
jq empty "$ROOT/dashboard-source.json"
test -f "$DASHBOARD"
jq empty "$DASHBOARD"

jq -e '
  (.panels | length >= 40) and
  ([.panels[].id] | length == (unique | length)) and
  ([.panels[].targets[]? | select(.datasource.type == "yesoreyeram-infinity-datasource")] | length == 4) and
  ([.. | strings | select(contains("${DS_"))] | length == 0) and
  ([.. | objects | .datasource?.uid? // empty] |
    all(. == "singbox-prometheus" or . == "singbox-infinity" or . == "-- Grafana --"))
' "$DASHBOARD" >/dev/null

while IFS='=' read -r name value; do
  case "$name" in
    *_SHA256)
      printf '%s' "$value" | grep -Eq '^[0-9a-f]{64}$' || {
        echo "Invalid pinned hash: $name" >&2
        exit 1
      }
      ;;
  esac
done < "$ROOT/module/core.conf"

grep -Fq 'http_addr = 127.0.0.1' "$ROOT/module/generate-config.sh"
grep -Fq -- '--web.listen-address="127.0.0.1:$PROMETHEUS_PORT"' "$ROOT/module/start-services.sh"
grep -Fq -- '--storage.tsdb.retention.time="$PROMETHEUS_RETENTION_TIME"' "$ROOT/module/start-services.sh"
grep -Fq -- '--storage.tsdb.retention.size="$PROMETHEUS_RETENTION_SIZE"' "$ROOT/module/start-services.sh"
grep -Fq 'auth_method: bearerToken' "$ROOT/module/generate-config.sh"
grep -Fq 'signatureType": "grafana' "$ROOT/module/install-infinity.sh"

test -f "$OUTPUT"
unzip -tq "$OUTPUT" >/dev/null
if unzip -Z1 "$OUTPUT" | grep -Eq '(^/|(^|/)\.\.(/|$))'; then
  echo "Unsafe path found in module ZIP" >&2
  exit 1
fi
for required in module.prop LICENSE customize.sh service.sh action.sh core.conf assets/dashboards/sing-box-observability.json; do
  unzip -Z1 "$OUTPUT" | grep -Fxq "$required" || {
    echo "Missing ZIP entry: $required" >&2
    exit 1
  }
done
sha256sum -c "$OUTPUT.sha256" >/dev/null

echo "Validation passed: $OUTPUT"
