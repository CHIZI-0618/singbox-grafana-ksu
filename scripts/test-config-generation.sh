#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEST_ROOT=$(mktemp -d /tmp/singbox-observability-config-test.XXXXXX)
trap 'rm -rf -- "$TEST_ROOT"' EXIT
RUNTIME="$TEST_ROOT/module"
STATE="$TEST_ROOT/state"

cp -R "$ROOT/build/stage" "$RUNTIME"
sed "s#^STATE_DIR=.*#STATE_DIR=$STATE#" "$RUNTIME/common.sh" > "$RUNTIME/common.sh.new"
mv "$RUNTIME/common.sh.new" "$RUNTIME/common.sh"
chmod 0755 "$RUNTIME"/*.sh

/bin/sh "$RUNTIME/generate-config.sh" >/dev/null

python3 - "$STATE/prometheus.yml" \
  "$STATE/provisioning/datasources/singbox.yaml" \
  "$STATE/provisioning/dashboards/singbox.yaml" <<'PY'
import sys
import yaml

prometheus, datasources, dashboards = [
    yaml.safe_load(open(path, encoding="utf-8")) for path in sys.argv[1:]
]
job = prometheus["scrape_configs"][0]
assert job["metrics_path"] == "/observability/v1/metrics"
assert job["authorization"]["type"] == "Bearer"
assert job["authorization"]["credentials"] == "singbox"
assert job["static_configs"][0]["targets"] == ["127.0.0.1:9090"]

items = {item["uid"]: item for item in datasources["datasources"]}
assert items["singbox-prometheus"]["url"] == "http://127.0.0.1:9091"
infinity = items["singbox-infinity"]
assert infinity["jsonData"]["auth_method"] == "bearerToken"
assert infinity["jsonData"]["allowedHosts"] == ["http://127.0.0.1:9090"]
assert infinity["secureJsonData"]["bearerToken"] == "singbox"

provider = dashboards["providers"][0]
assert provider["allowUiUpdates"] is True
assert provider["options"]["path"].endswith("/dashboards")
PY

sed -i "s/^SINGBOX_API_SECRET=.*/SINGBOX_API_SECRET=s'ing box:42/" "$STATE/settings.conf"
/bin/sh "$RUNTIME/generate-config.sh" >/dev/null
python3 - "$STATE/prometheus.yml" "$STATE/provisioning/datasources/singbox.yaml" <<'PY'
import sys
import yaml

prometheus = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
datasources = yaml.safe_load(open(sys.argv[2], encoding="utf-8"))
assert prometheus["scrape_configs"][0]["authorization"]["credentials"] == "s'ing box:42"
infinity = {item["uid"]: item for item in datasources["datasources"]}["singbox-infinity"]
assert infinity["secureJsonData"]["bearerToken"] == "s'ing box:42"
PY

grep -Fq 'http_addr = 127.0.0.1' "$STATE/grafana.ini"
grep -Fq 'http_port = 3000' "$STATE/grafana.ini"
test "$(stat -c '%a' "$STATE/grafana.ini")" = 600
test "$(stat -c '%a' "$STATE/prometheus.yml")" = 600
test "$(stat -c '%a' "$STATE/provisioning/datasources/singbox.yaml")" = 600
jq -e '([.. | strings | select(contains("${DS_"))] | length) == 0' \
  "$STATE/dashboards/sing-box-observability.json" >/dev/null

echo "Configuration generation test passed"
