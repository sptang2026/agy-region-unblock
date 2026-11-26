#!/usr/bin/env bash
set -euo pipefail

# uninstall.sh: 一键无痕还原 agy-region-unblock 的全部改动

TARGET_HOME="$HOME"
SKIP_LAUNCHCTL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --home) TARGET_HOME="${2:-}"; shift 2 ;;
    --no-launchctl) SKIP_LAUNCHCTL=1; shift ;;
    -h|--help)
      echo "Usage: $0 [--home <dir>] [--no-launchctl]"
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

STATE_DIR="$TARGET_HOME/.agy-region-unblock"
BACKUP_DIR="$STATE_DIR/backups"
CLASH_SCRIPT="$TARGET_HOME/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/profiles/Script.js"
IDE_SETTINGS="$TARGET_HOME/Library/Application Support/Antigravity IDE/User/settings.json"
PLIST="$TARGET_HOME/Library/LaunchAgents/com.agy-region-unblock.proxy-env.plist"

remove_block() {
  local file="$1"
  local start_marker="$2"
  local end_marker="$3"
  [[ -f "$file" ]] || return 0
  python3 - "$file" "$start_marker" "$end_marker" << 'PY'
import pathlib, re, sys
fp = pathlib.Path(sys.argv[1])
start, end = sys.argv[2], sys.argv[3]
content = fp.read_text(encoding="utf-8", errors="ignore")
pattern = re.compile(r"\n*" + re.escape(start) + r".*?" + re.escape(end) + r"\n*", re.S)
updated = pattern.sub("\n", content).rstrip() + ("\n" if content.strip() else "")
fp.write_text(updated, encoding="utf-8")
PY
}

echo "[uninstall] 正在清理代理环境变量块..."
remove_block "$TARGET_HOME/.zshrc" "# >>> agy-region-unblock (No-TUN Proxy) >>>" "# <<< agy-region-unblock <<<"
remove_block "$TARGET_HOME/.zprofile" "# >>> agy-region-unblock (Login Shell Proxy) >>>" "# <<< agy-region-unblock <<<"

echo "[uninstall] 正在卸载 LaunchAgent 并清除 GUI 代理环境变量..."
if [[ "$SKIP_LAUNCHCTL" -eq 0 ]]; then
  launchctl bootout "gui/$(id -u)/com.agy-region-unblock.proxy-env" 2>/dev/null || true
  for k in HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy NO_PROXY no_proxy; do
    launchctl unsetenv "$k" 2>/dev/null || true
  done
fi
rm -f "$PLIST"

echo "[uninstall] 正在恢复 Clash Verge 全局 Script.js..."
if [[ -f "$BACKUP_DIR/Script.js.orig" ]]; then
  cp -p "$BACKUP_DIR/Script.js.orig" "$CLASH_SCRIPT"
elif [[ -f "$CLASH_SCRIPT" ]]; then
  cat > "$CLASH_SCRIPT" << 'EOF'
// Define main function (script entry)

function main(config, profileName) {
  return config;
}
EOF
fi

if [[ -f "$BACKUP_DIR/ide_settings.json.orig" ]] && [[ -d "$(dirname "$IDE_SETTINGS")" ]]; then
  cp -p "$BACKUP_DIR/ide_settings.json.orig" "$IDE_SETTINGS"
fi

rm -f "$TARGET_HOME/.local/bin/agy-check"
rm -rf "$STATE_DIR"

echo "✅ 已全部无痕还原！请在 Clash Verge「订阅」页重载一次订阅，并重开终端即可完全恢复原状。"
