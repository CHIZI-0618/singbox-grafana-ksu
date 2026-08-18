#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEST_ROOT=$(mktemp -d /tmp/singbox-observability-config-test.XXXXXX)
trap 'rm -rf -- "$TEST_ROOT"' EXIT
RUNTIME="$TEST_ROOT/module"
STATE="$TEST_ROOT/state"
PRESEEDED_RUNTIME="$TEST_ROOT/preseeded-module"
PRESEEDED_STATE="$TEST_ROOT/preseeded-state"

cp -R "$ROOT/build/stage" "$RUNTIME"
sed "s#^STATE_DIR=.*#STATE_DIR=$STATE#" "$RUNTIME/common.sh" > "$RUNTIME/common.sh.new"
mv "$RUNTIME/common.sh.new" "$RUNTIME/common.sh"
chmod 0755 "$RUNTIME"/*.sh

cp -R "$ROOT/build/stage" "$PRESEEDED_RUNTIME"
sed "s#^STATE_DIR=.*#STATE_DIR=$PRESEEDED_STATE#" \
  "$PRESEEDED_RUNTIME/common.sh" > "$PRESEEDED_RUNTIME/common.sh.new"
mv "$PRESEEDED_RUNTIME/common.sh.new" "$PRESEEDED_RUNTIME/common.sh"
chmod 0755 "$PRESEEDED_RUNTIME"/*.sh
mkdir -p "$PRESEEDED_STATE/dashboards"
printf '%s\n' '{"title":"User supplied","uid":"user-supplied"}' > \
  "$PRESEEDED_STATE/dashboards/user-supplied.json"
/bin/sh "$PRESEEDED_RUNTIME/generate-config.sh" >/dev/null
test -f "$PRESEEDED_STATE/.default-dashboard-seeded"
test -f "$PRESEEDED_STATE/dashboards/user-supplied.json"
test ! -e "$PRESEEDED_STATE/dashboards/sing-box-observability.json"
printf '%s\n' '{"title":"Outside"}' > "$TEST_ROOT/outside-dashboard.json"
ln -s "$TEST_ROOT/outside-dashboard.json" "$PRESEEDED_STATE/dashboards/linked.json"
if /bin/sh "$PRESEEDED_RUNTIME/generate-config.sh" >/dev/null 2>&1; then
  echo "Symbolic-link dashboard was not rejected" >&2
  exit 1
fi
test "$(jq -r '.title' "$TEST_ROOT/outside-dashboard.json")" = "Outside"
rm -f -- "$PRESEEDED_STATE/dashboards/linked.json"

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
assert provider["disableDeletion"] is True
assert provider["options"]["path"].endswith("/dashboards")
PY

test -f "$STATE/.default-dashboard-seeded"
test -f "$STATE/dashboards/sing-box-observability.json"
jq '.title = "User customized dashboard"' \
  "$STATE/dashboards/sing-box-observability.json" > "$STATE/dashboards/.custom-dashboard.json"
mv "$STATE/dashboards/.custom-dashboard.json" "$STATE/dashboards/sing-box-observability.json"

sed -i "s/^SINGBOX_API_SECRET=.*/SINGBOX_API_SECRET=s'ing box:42/" "$STATE/settings.conf"
/bin/sh "$RUNTIME/generate-config.sh" >/dev/null
test "$(jq -r '.title' "$STATE/dashboards/sing-box-observability.json")" = \
  "User customized dashboard"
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
grep -Fq 'plugin_admin_enabled = false' "$STATE/grafana.ini"
grep -Fq 'preinstall_disabled = true' "$STATE/grafana.ini"
grep -Fq 'preinstall_auto_update = false' "$STATE/grafana.ini"
test "$(stat -c '%a' "$STATE/grafana.ini")" = 600
test "$(stat -c '%a' "$STATE/prometheus.yml")" = 600
test "$(stat -c '%a' "$STATE/provisioning/datasources/singbox.yaml")" = 600
jq -e '([.. | strings | select(contains("${DS_"))] | length) == 0' \
  "$STATE/dashboards/sing-box-observability.json" >/dev/null

sed -i 's/^GRAFANA_LISTEN_ADDR=.*/GRAFANA_LISTEN_ADDR=0.0.0.0/' "$STATE/settings.conf"
/bin/sh "$RUNTIME/generate-config.sh" >/dev/null
grep -Fq 'http_addr = 0.0.0.0' "$STATE/grafana.ini"

sed -i 's/^GRAFANA_LISTEN_ADDR=.*/GRAFANA_LISTEN_ADDR=8.8.8.8/' "$STATE/settings.conf"
if /bin/sh "$RUNTIME/generate-config.sh" >/dev/null 2>&1; then
  echo "Unsafe Grafana listen address was not rejected" >&2
  exit 1
fi
sed -i 's/^GRAFANA_LISTEN_ADDR=.*/GRAFANA_LISTEN_ADDR=0.0.0.0/' "$STATE/settings.conf"

rm -f -- "$STATE/dashboards/sing-box-observability.json"
/bin/sh "$RUNTIME/generate-config.sh" >/dev/null
test ! -e "$STATE/dashboards/sing-box-observability.json"

mkdir -p "$STATE/runtime/remove-me" "$TEST_ROOT/outside"
touch "$TEST_ROOT/outside/sentinel"
/bin/sh -c '. "${0%/*}/common.sh"; safe_remove_tree "$1"' \
  "$RUNTIME/path-safety-driver.sh" "$STATE/runtime/remove-me"
test ! -e "$STATE/runtime/remove-me"

if /bin/sh -c '. "${0%/*}/common.sh"; load_settings; unset GRAFANA_VERSION; validate_settings' \
  "$RUNTIME/path-safety-driver.sh" 2>/dev/null; then
  echo "Undefined runtime version was not rejected" >&2
  exit 1
fi

if /bin/sh -c '. "${0%/*}/common.sh"; safe_remove_tree "$1"' \
  "$RUNTIME/path-safety-driver.sh" "" 2>/dev/null; then
  echo "Empty recursive-delete path was not rejected" >&2
  exit 1
fi

ln -s "$TEST_ROOT/outside" "$STATE/runtime/linked-outside"
if /bin/sh -c '. "${0%/*}/common.sh"; safe_remove_tree "$1"' \
  "$RUNTIME/path-safety-driver.sh" "$STATE/runtime/linked-outside/sentinel" \
  2>/dev/null; then
  echo "Symbolic-link path escape was not rejected" >&2
  exit 1
fi
test -f "$TEST_ROOT/outside/sentinel"

if /bin/sh -c '. "${0%/*}/common.sh"; safe_remove_tree "$1"' \
  "$RUNTIME/path-safety-driver.sh" "$STATE/runtime/../.." 2>/dev/null; then
  echo "Parent-directory recursive-delete path was not rejected" >&2
  exit 1
fi

echo "Configuration generation test passed"
