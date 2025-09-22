#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILES=(/etc/proxysetter/config.env "$HOME/.proxysetter")
DEFAULT_NO_PROXY="localhost,127.0.0.1,::1,*.local,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"

load_config() {
  for f in "${CONFIG_FILES[@]}"; do
    if [[ -f "$f" ]]; then
      # shellcheck disable=SC1090
      source "$f"
    fi
  done
  PROXY_SCHEME=${PROXY_SCHEME:-http}
  NO_PROXY=${NO_PROXY:-$DEFAULT_NO_PROXY}
}

build_proxy_url() {
  local host="${PROXY_HOST:-}" port="${PROXY_PORT:-}" scheme="${PROXY_SCHEME:-http}"
  if [[ -z "$host" || -z "$port" ]]; then
    echo ""; return 0
  fi
  echo "${scheme}://${host}:${port}"
}

require_root_if_system() {
  local system_mode="$1"
  if [[ "$system_mode" == "1" && $EUID -ne 0 ]]; then
    echo "需要 root：请使用 sudo 执行 --system 模式" >&2
    exit 1
  fi
}

ensure_dir() {
  install -d -m 0755 "$1"
}

restart_service_if_exists() {
  local svc="$1"
  if systemctl is-enabled --quiet "$svc" 2>/dev/null || systemctl is-active --quiet "$svc" 2>/dev/null; then
    systemctl daemon-reload || true
    systemctl restart "$svc" || true
  fi
}
