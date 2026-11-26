#!/usr/bin/env bash
set -euo pipefail

# install-env.sh: 自动探测本地 Clash 代理端口并配置 macOS 免 TUN 环境变量（终端 + GUI LaunchAgent + Antigravity IDE）
# 用法:
#   ./scripts/install-env.sh [--port 7897] [--home "$HOME"] [--no-launchctl]

PORT=""
TARGET_HOME="$HOME"
SKIP_LAUNCHCTL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --port) PORT="${2:-}"; shift 2 ;;
    --home) TARGET_HOME="${2:-}"; shift 2 ;;
    --no-launchctl) SKIP_LAUNCHCTL=1; shift ;;
    -h|--help)
      echo "Usage: $0 [--port <port>] [--home <dir>] [--no-launchctl]"
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

detect_proxy_port() {
  # 1. Active macOS system proxy via scutil (only trust when HTTPEnable == 1)
  local sc_out="" sc_enabled="" sc_port=""
  if command -v scutil >/dev/null 2>&1; then
    sc_out="$(scutil --proxy 2>/dev/null || true)"
    sc_enabled="$(printf '%s\n' "$sc_out" | awk '/HTTPEnable/ {print $3; exit}')"
    sc_port="$(printf '%s\n' "$sc_out" | awk '/HTTPPort/ {print $3; exit}')"
    if [[ "$sc_enabled" == "1" ]] && [[ "$sc_port" =~ ^[0-9]+$ ]] && [[ "$sc_port" -gt 0 ]]; then
      echo "$sc_port"
      return 0
    fi
  fi

  # 2. Clash Verge Rev verge.yaml (verge_mixed_port) & config.yaml (mixed-port)
  local clash_base="$TARGET_HOME/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev"
  local verge_cfg="$clash_base/verge.yaml"
  if [[ -f "$verge_cfg" ]]; then
    local v_port
    v_port="$(awk -F: '/^[[:space:]]*verge_mixed_port[[:space:]]*:/ {gsub(/[[:space:]]/, "", $2); print $2; exit}' "$verge_cfg")"
    if [[ "$v_port" =~ ^[0-9]+$ ]] && [[ "$v_port" -gt 0 ]]; then
      echo "$v_port"
      return 0
    fi
  fi

  local clash_cfg="$clash_base/config.yaml"
  if [[ -f "$clash_cfg" ]]; then
    local cfg_port
    cfg_port="$(awk -F: '/^[[:space:]]*mixed-port[[:space:]]*:/ {gsub(/[[:space:]]/, "", $2); print $2; exit}' "$clash_cfg")"
    if [[ "$cfg_port" =~ ^[0-9]+$ ]] && [[ "$cfg_port" -gt 0 ]]; then
      echo "$cfg_port"
      return 0
    fi
  fi

  # 3. Probe common Clash ports
  for p in 7897 7890 7891 1087 6152; do
    if /usr/bin/nc -z -G 1 127.0.0.1 "$p" >/dev/null 2>&1; then
      echo "$p"
      return 0
    fi
  done

  echo "7897"
}

if [[ -z "$PORT" ]]; then
  PORT="$(detect_proxy_port)"
fi

if ! [[ "$PORT" =~ ^[0-9]+$ ]] || [[ "$PORT" -lt 1 ]] || [[ "$PORT" -gt 65535 ]]; then
  echo "Invalid proxy port: $PORT" >&2
  exit 1
fi

PROXY_URL="http://127.0.0.1:${PORT}"
NO_PROXY_VAL="localhost,127.0.0.1,::1,.local,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,feishu.cn,larksuite.com,aliyuncs.com,aliyun.com"
BACKUP_DIR="$TARGET_HOME/.agy-region-unblock/backups"
mkdir -p "$BACKUP_DIR"

backup_once() {
  local src="$1"
  local tag="$2"
  if [[ -f "$src" ]] && [[ ! -f "$BACKUP_DIR/${tag}.orig" ]]; then
    cp -p "$src" "$BACKUP_DIR/${tag}.orig"
  fi
}

upsert_block() {
  local file="$1"
  local start_marker="$2"
  local end_marker="$3"
  local block="$4"

  touch "$file"
  python3 - "$file" "$start_marker" "$end_marker" "$block" << 'PY'
import pathlib, re, sys

fp = pathlib.Path(sys.argv[1])
start, end, block = sys.argv[2], sys.argv[3], sys.argv[4]
content = fp.read_text(encoding="utf-8", errors="ignore")
pattern = re.compile(re.escape(start) + r".*?" + re.escape(end), re.S)
new_block = f"{start}\n{block.strip()}\n{end}"

if pattern.search(content):
    updated = pattern.sub(lambda _: new_block, content)
else:
    sep = "\n\n" if content and not content.endswith("\n\n") else ("\n" if content and not content.endswith("\n") else "")
    updated = content + sep + new_block + "\n"

fp.write_text(updated, encoding="utf-8")
PY
}

echo "[install-env] 检测到本地代理端口: ${PROXY_URL}"

# 1. ~/.zshrc
ZSHRC="$TARGET_HOME/.zshrc"
backup_once "$ZSHRC" "zshrc"
ZSHRC_BLOCK=$(cat << EOF
proxy_on() {
  export HTTP_PROXY="${PROXY_URL}"
  export HTTPS_PROXY="${PROXY_URL}"
  export ALL_PROXY="${PROXY_URL}"
  export http_proxy="\$HTTP_PROXY"
  export https_proxy="\$HTTPS_PROXY"
  export all_proxy="\$ALL_PROXY"
  export NO_PROXY="${NO_PROXY_VAL}"
  export no_proxy="\$NO_PROXY"
}

proxy_off() {
  unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy NO_PROXY no_proxy
}

export PATH="\$HOME/.local/bin:\$PATH"
if /usr/bin/nc -z -G 1 127.0.0.1 ${PORT} >/dev/null 2>&1; then
  proxy_on
fi
EOF
)
upsert_block "$ZSHRC" "# >>> agy-region-unblock (No-TUN Proxy) >>>" "# <<< agy-region-unblock <<<" "$ZSHRC_BLOCK"

# 2. ~/.zprofile (for GUI / login shell)
ZPROFILE="$TARGET_HOME/.zprofile"
backup_once "$ZPROFILE" "zprofile"
ZPROFILE_BLOCK=$(cat << EOF
export PATH="\$HOME/.local/bin:\$PATH"
if /usr/bin/nc -z -G 1 127.0.0.1 ${PORT} >/dev/null 2>&1; then
  export HTTP_PROXY="${PROXY_URL}"
  export HTTPS_PROXY="${PROXY_URL}"
  export ALL_PROXY="${PROXY_URL}"
  export http_proxy="\$HTTP_PROXY"
  export https_proxy="\$HTTPS_PROXY"
  export all_proxy="\$ALL_PROXY"
  export NO_PROXY="${NO_PROXY_VAL}"
  export no_proxy="\$NO_PROXY"
fi
EOF
)
upsert_block "$ZPROFILE" "# >>> agy-region-unblock (Login Shell Proxy) >>>" "# <<< agy-region-unblock <<<" "$ZPROFILE_BLOCK"

# 3. macOS LaunchAgent (ensures Dock/Spotlight-launched Antigravity 2.0 receives env vars)
LAUNCH_DIR="$TARGET_HOME/Library/LaunchAgents"
mkdir -p "$LAUNCH_DIR"
PLIST="$LAUNCH_DIR/com.agy-region-unblock.proxy-env.plist"
cat > "$PLIST" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.agy-region-unblock.proxy-env</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/sh</string>
    <string>-c</string>
    <string>NO_PROXY_VAL="${NO_PROXY_VAL}"; /bin/launchctl setenv HTTP_PROXY ${PROXY_URL} HTTPS_PROXY ${PROXY_URL} ALL_PROXY ${PROXY_URL} http_proxy ${PROXY_URL} https_proxy ${PROXY_URL} all_proxy ${PROXY_URL} NO_PROXY "\$NO_PROXY_VAL" no_proxy "\$NO_PROXY_VAL"</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
EOF

plutil -lint "$PLIST" >/dev/null

if [[ "$SKIP_LAUNCHCTL" -eq 0 ]]; then
  launchctl bootout "gui/$(id -u)/com.agy-region-unblock.proxy-env" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null || true
  # Apply immediately for current GUI session
  launchctl setenv HTTP_PROXY "$PROXY_URL" HTTPS_PROXY "$PROXY_URL" ALL_PROXY "$PROXY_URL" \
    http_proxy "$PROXY_URL" https_proxy "$PROXY_URL" all_proxy "$PROXY_URL" \
    NO_PROXY "$NO_PROXY_VAL" no_proxy "$NO_PROXY_VAL"
fi

# 4. Antigravity IDE settings.json (only if IDE config directory already exists)
IDE_SETTINGS="$TARGET_HOME/Library/Application Support/Antigravity IDE/User/settings.json"
if [[ -d "$(dirname "$IDE_SETTINGS")" ]]; then
  backup_once "$IDE_SETTINGS" "ide_settings.json"
  python3 - "$IDE_SETTINGS" "$PROXY_URL" << 'PY'
import json, pathlib, sys
fp = pathlib.Path(sys.argv[1])
proxy_url = sys.argv[2]
data = {}
if fp.exists():
    try:
        data = json.loads(fp.read_text(encoding="utf-8"))
    except Exception:
        data = {}
if isinstance(data, dict):
    data["http.proxy"] = proxy_url
    fp.write_text(json.dumps(data, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")
PY
fi

echo "[install-env] 完成: 终端 (.zshrc/.zprofile)、macOS 桌面 LaunchAgent 与 IDE 免 TUN 代理已配置为 ${PROXY_URL}"
