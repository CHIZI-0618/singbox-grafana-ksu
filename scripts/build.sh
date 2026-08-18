#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BUILD="$ROOT/build"
STAGE="$BUILD/stage"
VERSION=$(sed -n 's/^version=//p' "$ROOT/module.prop")
OUTPUT="$BUILD/singbox-observability-stack-$VERSION.zip"

for command_name in jq zip unzip sha256sum; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "Missing build dependency: $command_name" >&2
    exit 1
  }
done

rm -rf -- "$BUILD"
mkdir -p "$STAGE/assets/dashboards"
cp "$ROOT/module.prop" "$STAGE/module.prop"
cp "$ROOT/LICENSE" "$STAGE/LICENSE"
cp -R "$ROOT/module/." "$STAGE/"

jq '
  del(.__inputs, .__elements) |
  .id = null |
  .version = 1 |
  walk(
    if type == "string" then
      gsub("\\$\\{DS_PROMETHEUS\\}"; "singbox-prometheus") |
      gsub("\\$\\{DS_INFINITY\\}"; "singbox-infinity")
    else
      .
    end
  )
' "$ROOT/dashboard-source.json" > "$STAGE/assets/dashboards/sing-box-observability.json"

find "$STAGE" -type f -name '*.sh' -exec chmod 0755 {} \;
chmod 0644 "$STAGE/module.prop" "$STAGE/core.conf" "$STAGE/config/default-settings.conf"
chmod 0644 "$STAGE/assets/dashboards/sing-box-observability.json"

(
  cd "$STAGE"
  zip -q -r "$OUTPUT" .
)

sha256sum "$OUTPUT" > "$OUTPUT.sha256"
echo "Built $OUTPUT"
echo "SHA-256: $(cut -d ' ' -f 1 "$OUTPUT.sha256")"
