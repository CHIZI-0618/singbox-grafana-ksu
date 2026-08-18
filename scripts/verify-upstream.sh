#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
source "$ROOT/module/core.conf"

grafana_hash=$(curl -fsSL --max-time 30 "$GRAFANA_URL.sha256" | awk '{ print $1 }')
test "$grafana_hash" = "$GRAFANA_SHA256" || {
  echo "Grafana upstream hash mismatch" >&2
  exit 1
}

prometheus_sums_url="https://github.com/prometheus/prometheus/releases/download/v$PROMETHEUS_VERSION/sha256sums.txt"
prometheus_hash=$(curl -fsSL --max-time 30 "$prometheus_sums_url" | awk -v name="$PROMETHEUS_ARCHIVE" '$2 == name { print $1 }')
test "$prometheus_hash" = "$PROMETHEUS_SHA256" || {
  echo "Prometheus upstream hash mismatch" >&2
  exit 1
}

grafana_prometheus_plugin_hash=$(
  curl -fsSL --max-time 30 \
    "https://grafana.com/api/plugins/$GRAFANA_PROMETHEUS_PLUGIN_ID/versions/$GRAFANA_PROMETHEUS_PLUGIN_VERSION" |
    jq -r '.packages["linux-arm64"].sha256'
)
test "$grafana_prometheus_plugin_hash" = "$GRAFANA_PROMETHEUS_PLUGIN_SHA256" || {
  echo "Grafana Prometheus datasource upstream hash mismatch" >&2
  exit 1
}

infinity_hash=$(curl -fsSL --max-time 30 https://grafana.com/api/plugins/yesoreyeram-infinity-datasource |
  jq -r '.packages["linux-arm64"].sha256')
test "$infinity_hash" = "$INFINITY_SHA256" || {
  echo "Infinity upstream hash mismatch" >&2
  exit 1
}

echo "All pinned upstream SHA-256 values match official release metadata"
