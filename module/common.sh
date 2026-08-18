#!/system/bin/sh

MODDIR=${0%/*}
. "$MODDIR/core.conf"

STATE_DIR=/data/adb/singbox-observability
SETTINGS_FILE="$STATE_DIR/settings.conf"
RUNTIME_DIR="$STATE_DIR/runtime"
GRAFANA_RUNTIME_DIR="$RUNTIME_DIR/grafana"
PROMETHEUS_RUNTIME_DIR="$RUNTIME_DIR/prometheus"
GRAFANA_HOME_DIR="$GRAFANA_RUNTIME_DIR/$GRAFANA_VERSION"
PROMETHEUS_HOME_DIR="$PROMETHEUS_RUNTIME_DIR/$PROMETHEUS_VERSION"
GRAFANA_BIN="$GRAFANA_HOME_DIR/bin/grafana"
PROMETHEUS_BIN="$PROMETHEUS_HOME_DIR/prometheus"
PROMTOOL_BIN="$PROMETHEUS_HOME_DIR/promtool"
PLUGIN_DIR="$STATE_DIR/plugins"
GRAFANA_CONFIG="$STATE_DIR/grafana.ini"
PROMETHEUS_CONFIG="$STATE_DIR/prometheus.yml"
PROMETHEUS_DATA="$STATE_DIR/prometheus-data"
GRAFANA_DATA="$STATE_DIR/grafana-data"
PROVISIONING_DIR="$STATE_DIR/provisioning"
GRAFANA_DASHBOARD_DIR="$STATE_DIR/dashboards"
LOG_DIR="$STATE_DIR/logs"
GRAFANA_PID_FILE="$STATE_DIR/grafana.pid"
PROMETHEUS_PID_FILE="$STATE_DIR/prometheus.pid"
ADMIN_PASSWORD_FILE="$STATE_DIR/grafana-admin-password"
GRAFANA_SECRET_KEY_FILE="$STATE_DIR/grafana-secret-key"
CA_BUNDLE="$STATE_DIR/cacert.pem"
KSU_BUSYBOX=/data/adb/ksu/bin/busybox

fail() {
  echo "! $*" >&2
  return 1
}

run_busybox() {
  if [ -x "$KSU_BUSYBOX" ]; then
    "$KSU_BUSYBOX" "$@"
  else
    "$@"
  fi
}

setting() {
  key=$1
  fallback=$2
  value=
  if [ -f "$SETTINGS_FILE" ]; then
    value=$(sed -n "s/^${key}=//p" "$SETTINGS_FILE" | tail -n 1 | tr -d '\r')
  fi
  if [ -z "$value" ]; then
    value=$fallback
  fi
  printf '%s' "$value"
}

load_settings() {
  GRAFANA_PORT=$(setting GRAFANA_PORT 3000)
  GRAFANA_LISTEN_ADDR=$(setting GRAFANA_LISTEN_ADDR 127.0.0.1)
  PROMETHEUS_PORT=$(setting PROMETHEUS_PORT 9091)
  SINGBOX_API_URL=$(setting SINGBOX_API_URL http://127.0.0.1:9090/observability/v1)
  SINGBOX_API_SECRET=$(setting SINGBOX_API_SECRET singbox)
  SINGBOX_PROMETHEUS_TARGET=$(setting SINGBOX_PROMETHEUS_TARGET 127.0.0.1:9090)
  SINGBOX_METRICS_PATH=$(setting SINGBOX_METRICS_PATH /observability/v1/metrics)
  PROMETHEUS_SCRAPE_INTERVAL=$(setting PROMETHEUS_SCRAPE_INTERVAL 15s)
  PROMETHEUS_RETENTION_TIME=$(setting PROMETHEUS_RETENTION_TIME 30d)
  PROMETHEUS_RETENTION_SIZE=$(setting PROMETHEUS_RETENTION_SIZE 512MB)
  MIN_FREE_SPACE_MB=$(setting MIN_FREE_SPACE_MB 1536)
  MAX_LOG_SIZE_MB=$(setting MAX_LOG_SIZE_MB 10)
}

is_uint() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

is_safe_path_component() {
  case "$1" in
    ''|.|..|*[!A-Za-z0-9._-]*) return 1 ;;
    *) return 0 ;;
  esac
}

state_path_is_safe() {
  target=$1
  [ -n "$target" ] || { fail "Refusing empty state path"; return 1; }
  case "$target" in
    "$STATE_DIR"/*) ;;
    *) fail "Refusing path outside $STATE_DIR: $target"; return 1 ;;
  esac

  leaf=${target##*/}
  case "$leaf" in
    ''|.|..) fail "Refusing unsafe state path: $target"; return 1 ;;
  esac

  parent=${target%/*}
  [ -d "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ] || {
    fail "State directory is missing or is a symbolic link: $STATE_DIR"
    return 1
  }
  state_real=$(CDPATH= cd -P "$STATE_DIR" 2>/dev/null && pwd -P) || return 1
  parent_real=$(CDPATH= cd -P "$parent" 2>/dev/null && pwd -P) || {
    fail "Cannot verify state path parent: $parent"
    return 1
  }
  case "$parent_real" in
    "$state_real"|"$state_real"/*) return 0 ;;
    *) fail "Refusing path through a link outside $STATE_DIR: $target"; return 1 ;;
  esac
}

safe_remove_file() {
  target=$1
  state_path_is_safe "$target" || return 1
  rm -f "$target"
}

safe_remove_tree() {
  target=$1
  state_path_is_safe "$target" || return 1
  rm -rf "$target"
}

validate_settings() {
  is_safe_path_component "$GRAFANA_VERSION" || return 1
  is_safe_path_component "$PROMETHEUS_VERSION" || return 1
  is_safe_path_component "$GRAFANA_PROMETHEUS_PLUGIN_VERSION" || return 1
  is_safe_path_component "$GRAFANA_PROMETHEUS_PLUGIN_ID" || return 1
  is_safe_path_component "$INFINITY_VERSION" || return 1
  is_safe_path_component "$INFINITY_PLUGIN_ID" || return 1
  is_uint "$GRAFANA_PORT" || return 1
  is_uint "$PROMETHEUS_PORT" || return 1
  is_uint "$MIN_FREE_SPACE_MB" || return 1
  is_uint "$MAX_LOG_SIZE_MB" || return 1
  [ "$GRAFANA_PORT" -ge 1 ] && [ "$GRAFANA_PORT" -le 65535 ] || return 1
  [ "$PROMETHEUS_PORT" -ge 1 ] && [ "$PROMETHEUS_PORT" -le 65535 ] || return 1
  [ "$GRAFANA_PORT" != "$PROMETHEUS_PORT" ] || return 1
  case "$GRAFANA_LISTEN_ADDR" in
    127.0.0.1|0.0.0.0) ;;
    *) return 1 ;;
  esac
  [ -n "$SINGBOX_API_SECRET" ] || return 1
  printf '%s' "$SINGBOX_API_URL" | grep -Eq '^https?://[^[:space:]]+$' || return 1
  printf '%s' "$SINGBOX_PROMETHEUS_TARGET" | grep -Eq '^[^[:space:]]+:[0-9]+$' || return 1
  printf '%s' "$SINGBOX_METRICS_PATH" | grep -Eq '^/[^[:space:]]*$' || return 1
  printf '%s' "$PROMETHEUS_SCRAPE_INTERVAL" | grep -Eq '^[0-9]+(ms|s|m|h|d|w|y)$' || return 1
  printf '%s' "$PROMETHEUS_RETENTION_TIME" | grep -Eq '^[0-9]+(ms|s|m|h|d|w|y)$' || return 1
  printf '%s' "$PROMETHEUS_RETENTION_SIZE" | grep -Eq '^[0-9]+(B|KB|MB|GB|TB|PB)$' || return 1
  return 0
}

ensure_state() {
  umask 077
  for directory in "$STATE_DIR" "$RUNTIME_DIR" "$GRAFANA_RUNTIME_DIR" \
    "$PROMETHEUS_RUNTIME_DIR" "$PLUGIN_DIR" "$GRAFANA_DATA" \
    "$PROMETHEUS_DATA" "$GRAFANA_DASHBOARD_DIR" "$PROVISIONING_DIR" \
    "$PROVISIONING_DIR/dashboards" "$PROVISIONING_DIR/datasources" \
    "$PROVISIONING_DIR/plugins" "$LOG_DIR"; do
    [ ! -L "$directory" ] || {
      fail "Refusing symbolic link in managed directory layout: $directory"
      return 1
    }
  done
  mkdir -p "$STATE_DIR" "$RUNTIME_DIR" "$GRAFANA_RUNTIME_DIR" \
    "$PROMETHEUS_RUNTIME_DIR" "$PLUGIN_DIR" "$GRAFANA_DATA" \
    "$PROMETHEUS_DATA" "$GRAFANA_DASHBOARD_DIR" "$PROVISIONING_DIR/dashboards" \
    "$PROVISIONING_DIR/datasources" "$PROVISIONING_DIR/plugins" "$LOG_DIR" || return 1
  chmod 0700 "$STATE_DIR" "$RUNTIME_DIR" "$GRAFANA_RUNTIME_DIR" \
    "$PROMETHEUS_RUNTIME_DIR" "$PLUGIN_DIR" "$GRAFANA_DATA" \
    "$PROMETHEUS_DATA" "$LOG_DIR"

  if [ ! -f "$SETTINGS_FILE" ]; then
    cp "$MODDIR/config/default-settings.conf" "$SETTINGS_FILE" || return 1
    chmod 0600 "$SETTINGS_FILE"
  fi

  if [ ! -s "$ADMIN_PASSWORD_FILE" ]; then
    head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$ADMIN_PASSWORD_FILE" || return 1
    chmod 0600 "$ADMIN_PASSWORD_FILE"
    echo "- Generated Grafana admin password: $(cat "$ADMIN_PASSWORD_FILE")"
    echo "- Password file: $ADMIN_PASSWORD_FILE"
  fi

  load_settings
  validate_settings || {
    echo "! Invalid settings in $SETTINGS_FILE" >&2
    return 1
  }
  return 0
}

free_space_ok() {
  required_mb=${1:-$MIN_FREE_SPACE_MB}
  is_uint "$required_mb" || return 1
  required_kb=$((required_mb * 1024))
  available_kb=$(df -Pk "$STATE_DIR" 2>/dev/null | awk 'NR == 2 { print $4 }')
  is_uint "$available_kb" || return 1
  if [ "$available_kb" -lt "$required_kb" ]; then
    echo "! Need ${required_mb} MiB free under $STATE_DIR; available ${available_kb} KiB" >&2
    return 1
  fi
  return 0
}

download_file() {
  url=$1
  output=$2
  safe_remove_file "$output" || return 1
  if command -v curl >/dev/null 2>&1 && curl -fL --retry 3 --connect-timeout 15 -o "$output" "$url"; then
    return 0
  fi
  safe_remove_file "$output" || return 1
  if run_busybox wget -O "$output" "$url"; then
    return 0
  fi
  safe_remove_file "$output" || return 1
  echo "- Retrying with certificate validation disabled; SHA-256 remains mandatory"
  if run_busybox wget --no-check-certificate -O "$output" "$url"; then
    return 0
  fi
  safe_remove_file "$output" || return 1
  return 1
}

verify_sha256() {
  file=$1
  expected=$2
  actual=$(run_busybox sha256sum "$file" | awk '{ print $1 }')
  [ "$actual" = "$expected" ] || {
    echo "! SHA-256 mismatch: expected $expected, got $actual" >&2
    return 1
  }
  return 0
}

yaml_quote() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"
}

api_origin() {
  printf '%s' "$SINGBOX_API_URL" | sed 's#^\(http[s]*://[^/]*\).*#\1#'
}

http_bearer_ok() {
  url=$1
  token=$2
  if command -v curl >/dev/null 2>&1; then
    curl -fsS --max-time 5 -H "Authorization: Bearer $token" "$url" >/dev/null 2>&1
  else
    run_busybox wget -q --header "Authorization: Bearer $token" -O /dev/null "$url" >/dev/null 2>&1
  fi
}

rotate_log() {
  file=$1
  [ -f "$file" ] || return 0
  size=$(wc -c < "$file" 2>/dev/null | tr -d ' ')
  is_uint "$size" || return 0
  limit=$((MAX_LOG_SIZE_MB * 1024 * 1024))
  if [ "$size" -gt "$limit" ]; then
    safe_remove_file "$file.1" || return 1
    mv "$file" "$file.1"
  fi
}

create_ca_bundle() {
  : > "$CA_BUNDLE"
  for cert in /system/etc/security/cacerts/*; do
    if [ -f "$cert" ]; then
      cat "$cert" >> "$CA_BUNDLE"
      printf '\n' >> "$CA_BUNDLE"
    fi
  done
  if [ ! -s "$CA_BUNDLE" ]; then
    safe_remove_file "$CA_BUNDLE" || return 1
  fi
  chmod 0600 "$CA_BUNDLE" 2>/dev/null || true
}

read_pid() {
  file=$1
  [ -s "$file" ] || return 1
  pid=$(cat "$file" 2>/dev/null)
  case "$pid" in ''|*[!0-9]*) return 1 ;; esac
  printf '%s' "$pid"
}

pid_running() {
  file=$1
  expected=$2
  pid=$(read_pid "$file") || return 1
  kill -0 "$pid" 2>/dev/null || return 1
  if [ -r "/proc/$pid/cmdline" ]; then
    tr '\000' ' ' < "/proc/$pid/cmdline" | grep -Fq "$expected" || return 1
  fi
  return 0
}

stop_pid() {
  file=$1
  expected=$2
  pid=$(read_pid "$file") || { safe_remove_file "$file"; return 0; }
  if pid_running "$file" "$expected"; then
    kill "$pid" 2>/dev/null || true
    count=0
    while kill -0 "$pid" 2>/dev/null && [ "$count" -lt 15 ]; do
      sleep 1
      count=$((count + 1))
    done
    kill -9 "$pid" 2>/dev/null || true
  fi
  safe_remove_file "$file"
}

http_ok() {
  url=$1
  shift
  if command -v curl >/dev/null 2>&1; then
    curl -fsS --max-time 5 "$@" "$url" >/dev/null 2>&1
  else
    run_busybox wget -q -O /dev/null "$url" >/dev/null 2>&1
  fi
}
