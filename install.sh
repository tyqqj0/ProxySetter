#!/usr/bin/env bash
set -euo pipefail

# ProxySetter installer: installs v2rayA (+ v2ray or xray), creates config dir, and installs proxyon/proxyoff.
# Supported OS: Debian/Ubuntu with systemd.

CORE_IMPL="v2ray" # default core. can be switched to xray by passing --xray
NFTABLES_SUPPORT=""
UBUNTU_MIRROR=""  # optional: tsinghua | tencent
CORE_SOURCE="apt"  # apt | script
CN_ACCEL="0"       # 1 enables CN-optimized URLs for scripts when possible

usage() {
  cat <<USAGE
Usage: sudo ./install.sh [--xray] [--nftables-support] [--no-start] [--mirror tsinghua|tencent] [--core-source apt|script] [--cn]

Options:
  --xray                Install xray instead of v2ray core
  --nftables-support    Export V2RAYA_NFTABLES_SUPPORT=1 to systemd env for v2rayA
  --no-start            Do not start/enable v2raya.service automatically
  --mirror <name>       Switch Ubuntu APT mirror to tsinghua or tencent (backs up sources.list)
  --core-source <src>   Install core via 'apt' (default) or upstream 'script'
  --cn                  Enable China acceleration for upstream scripts (use domestic mirrors)
USAGE
}

NO_START=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --xray)
      CORE_IMPL="xray"; shift ;;
    --nftables-support)
      NFTABLES_SUPPORT="1"; shift ;;
    --no-start)
      NO_START=1; shift ;;
    --mirror)
      case "${2:-}" in
        tsinghua|tuna)
          UBUNTU_MIRROR="tsinghua" ;;
        tencent|tencentyun|qcloud)
          UBUNTU_MIRROR="tencent" ;;
        *)
          echo "Unknown mirror: ${2:-} (supported: tsinghua,tencent)" >&2; exit 1 ;;
      esac
      shift 2 ;;
    --core-source)
      case "${2:-}" in
        apt|script)
          CORE_SOURCE="${2}" ;;
        *) echo "Unknown core source: ${2:-} (supported: apt|script)" >&2; exit 1 ;;
      esac
      shift 2 ;;
    --cn)
      CN_ACCEL="1"; shift ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ $EUID -ne 0 ]]; then
  echo "Please run as root: sudo ./install.sh" >&2
  exit 1
fi

# Helper: determine Ubuntu codename
get_ubuntu_codename() {
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}"
    return 0
  fi
  command -v lsb_release >/dev/null 2>&1 && lsb_release -sc || true
}

# Helper: optionally switch Ubuntu mirror
maybe_switch_ubuntu_mirror() {
  local choice="$1"
  [[ -z "$choice" ]] && return 0
  local base=""
  case "$choice" in
    tsinghua)
      base="https://mirrors.tuna.tsinghua.edu.cn/ubuntu" ;;
    tencent)
      base="https://mirrors.cloud.tencent.com/ubuntu" ;;
    *) return 0 ;;
  esac
  local codename
  codename="$(get_ubuntu_codename)"
  if [[ -z "$codename" ]]; then
    echo "Could not determine Ubuntu codename. Skipping mirror switch." >&2
    return 0
  fi
  if [[ ! -f /etc/apt/sources.list.backup.proxysetter ]]; then
    cp -a /etc/apt/sources.list /etc/apt/sources.list.backup.proxysetter 2>/dev/null || true
  fi
  cat > /etc/apt/sources.list <<EOF
deb $base $codename main restricted universe multiverse
deb $base $codename-updates main restricted universe multiverse
deb $base $codename-backports main restricted universe multiverse
deb $base $codename-security main restricted universe multiverse
EOF
  echo "Switched Ubuntu APT mirror to $choice ($base). Backup: /etc/apt/sources.list.backup.proxysetter"
}

# 1) Prepare config directories
install -d -m 0755 /etc/proxysetter
if [[ ! -f /etc/proxysetter/config.env ]]; then
  cat > /etc/proxysetter/config.env <<EOC
# ProxySetter system config
# PROXY_HOST=127.0.0.1
# PROXY_PORT=7890
# PROXY_SCHEME=http
# NO_PROXY=localhost,127.0.0.1,::1,*.local,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16
EOC
  echo "Wrote example /etc/proxysetter/config.env"
fi

# 2) Optionally switch APT mirror, then install v2rayA via official APT source
maybe_switch_ubuntu_mirror "$UBUNTU_MIRROR"
install -d -m 0755 /etc/apt/keyrings
if [[ ! -f /etc/apt/keyrings/v2raya.asc ]]; then
  wget -qO - https://apt.v2raya.org/key/public-key.asc | tee /etc/apt/keyrings/v2raya.asc >/dev/null
fi
if [[ ! -f /etc/apt/sources.list.d/v2raya.list ]]; then
  echo "deb [signed-by=/etc/apt/keyrings/v2raya.asc] https://apt.v2raya.org/ v2raya main" | tee /etc/apt/sources.list.d/v2raya.list >/dev/null
fi
apt-get update -y

# Helper: echo GitHub URL with optional CN mirror prefix
github_url() {
  local u="$1"
  if [[ "$CN_ACCEL" == "1" ]]; then
    echo "https://mirror.ghproxy.com/${u}"
  else
    echo "$u"
  fi
}

install_core_via_script() {
  local impl="$1"
  local script_url=""
  if [[ "$impl" == "xray" ]]; then
    script_url="$(github_url "https://raw.githubusercontent.com/XTLS/Xray-install/main/install-release.sh")"
  else
    script_url="$(github_url "https://raw.githubusercontent.com/v2fly/fhs-install-v2ray/master/install-release.sh")"
  fi
  echo "Installing $impl core via upstream script..."
  # Ensure required tools for script installation
  apt-get install -y --no-install-recommends curl ca-certificates tar xz-utils >/dev/null
  update-ca-certificates || true
  # Run install script (non-interactive). The script itself will handle download and install.
  if ! bash -c "$(curl -fsSL "$script_url")"; then
    echo "Failed to install $impl via script from $script_url" >&2
    exit 1
  fi
  # Stop and disable system services; v2rayA manages the core itself.
  systemctl disable --now v2ray.service 2>/dev/null || true
  systemctl disable --now xray.service 2>/dev/null || true
}

if [[ "$CORE_SOURCE" == "script" ]]; then
  # Install only v2rayA from apt to avoid slow core download from apt.v2raya.org
  apt-get install -y --no-install-recommends v2raya
  install_core_via_script "$CORE_IMPL"
else
  if [[ "$CORE_IMPL" == "xray" ]]; then
    apt-get install -y v2raya xray
  else
    apt-get install -y v2raya v2ray
  fi
fi

# 3) Setup systemd env for nftables support if requested
if [[ -n "$NFTABLES_SUPPORT" ]]; then
  mkdir -p /etc/systemd/system/v2raya.service.d
  cat > /etc/systemd/system/v2raya.service.d/env.conf <<EOS
[Service]
Environment=V2RAYA_NFTABLES_SUPPORT=1
EOS
  systemctl daemon-reload
fi

# 4) Start and enable service unless --no-start
if [[ $NO_START -eq 0 ]]; then
  systemctl start v2raya.service || true
  systemctl enable v2raya.service || true
fi

# 5) Install scripts and shared library
install -d -m 0755 /usr/local/bin
install -d -m 0755 /usr/local/lib/proxysetter
install -m 0644 scripts/common.sh /usr/local/lib/proxysetter/common.sh || true
install -m 0755 scripts/proxyon /usr/local/bin/proxyon || true
install -m 0755 scripts/proxyoff /usr/local/bin/proxyoff || true
install -m 0755 scripts/proxystart /usr/local/bin/proxystart || true

# 6) Create apt and docker dirs (not enabling by default)
install -d -m 0755 /etc/apt/apt.conf.d
install -d -m 0755 /etc/systemd/system/docker.service.d

echo "\nInstallation completed. You can run 'proxyon' and 'proxyoff'."
