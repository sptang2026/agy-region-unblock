#!/usr/bin/env bash
set -euo pipefail

# setup.sh: agy-region-unblock 终端一键安装入口（严格分两阶段执行）
# 阶段一：解决核心刚需（免 TUN 代理 + 个人免费 WARP + 节点体检 + Clash 干净分流 + agy-check）
# 阶段二：核心解决后，先解释利弊再询问是否需要隐藏国内社媒属地

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
CLASH_DIR="$HOME/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev"
MIHOMO="/Applications/Clash Verge.app/Contents/MacOS/verge-mihomo"

echo "============================================================"
echo "  agy-region-unblock | Antigravity 免 TUN 与地区限制修复工具"
echo "============================================================"
echo ""

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "当前一键脚本面向 macOS + Clash Verge Rev；其他系统请参考 AGENTS.md 或 README.md。" >&2
  exit 1
fi

if [[ ! -d "$CLASH_DIR/profiles" ]]; then
  echo "未检测到 Clash Verge Rev 配置目录: $CLASH_DIR" >&2
  echo "请先安装 Clash Verge Rev 并导入你的代理订阅后再运行本脚本。" >&2
  exit 1
fi

echo "▶ [阶段一] 正在配置免 TUN 代理环境、体检节点并生成 Clash 智能分流..."
echo "  （全程不动你当前的 Clash 连接，原始文件均会自动备份到 ~/.agy-region-unblock/backups）"
echo ""

# 1. 免 TUN 环境变量
bash "$REPO_DIR/scripts/install-env.sh"

# 2. 安装 agy-check 到 ~/.local/bin
mkdir -p "$HOME/.local/bin"
cp "$REPO_DIR/scripts/agy-check" "$HOME/.local/bin/agy-check"
chmod 755 "$HOME/.local/bin/agy-check"

# 3. 并发体检当前订阅节点（若 mihomo 存在）
PROBE_JSON="/tmp/agy_setup_probe_$$.json"
trap 'rm -f "$PROBE_JSON"' EXIT
PROBE_ARG=()
if [[ -x "$MIHOMO" ]]; then
  echo ""
  echo "▶ 正在并发体检你当前订阅的节点（不消耗 AI 配额）..."
  if python3 "$REPO_DIR/scripts/agy-check" --json > "$PROBE_JSON" 2>/dev/null; then
    PROBE_ARG=(--probe-json "$PROBE_JSON")
    python3 - "$PROBE_JSON" << 'PY'
import json, sys
rows = json.load(open(sys.argv[1]))
greens = [r for r in rows if r["status"] == "green"]
reds = [r for r in rows if r["status"] == "red"]
print(f"  体检完成：共 {len(rows)} 个节点 → 🟢 干净推荐 {len(greens)} 个 | 🔴 禁区/送中/断连 {len(reds)} 个")
PY
  fi
fi

# 4. 检测端口并生成阶段一 Clash 全局脚本（默认社媒直连最省流量）
detect_port() {
  local sc_out sc_en sc_p v_p c_p
  sc_out="$(scutil --proxy 2>/dev/null || true)"
  sc_en="$(printf '%s\n' "$sc_out" | awk '/HTTPEnable/ {print $3; exit}')"
  sc_p="$(printf '%s\n' "$sc_out" | awk '/HTTPPort/ {print $3; exit}')"
  if [[ "$sc_en" == "1" ]] && [[ "$sc_p" =~ ^[0-9]+$ ]] && [[ "$sc_p" -gt 0 ]]; then
    echo "$sc_p"; return 0
  fi
  if [[ -f "$CLASH_DIR/verge.yaml" ]]; then
    v_p="$(awk -F: '/^[[:space:]]*verge_mixed_port[[:space:]]*:/ {gsub(/[[:space:]]/, "", $2); print $2; exit}' "$CLASH_DIR/verge.yaml")"
    if [[ "$v_p" =~ ^[0-9]+$ ]] && [[ "$v_p" -gt 0 ]]; then
      echo "$v_p"; return 0
    fi
  fi
  if [[ -f "$CLASH_DIR/config.yaml" ]]; then
    c_p="$(awk -F: '/^[[:space:]]*mixed-port[[:space:]]*:/ {gsub(/[[:space:]]/, "", $2); print $2; exit}' "$CLASH_DIR/config.yaml")"
    if [[ "$c_p" =~ ^[0-9]+$ ]] && [[ "$c_p" -gt 0 ]]; then
      echo "$c_p"; return 0
    fi
  fi
  echo "7897"
}
PORT="$(detect_port)"
python3 "$REPO_DIR/scripts/setup-clash.py" --proxy "http://127.0.0.1:${PORT}" --disable-social "${PROBE_ARG[@]}"

echo ""
echo "============================================================"
echo "✅ [阶段一完成] 核心问题已解决！"
echo "============================================================"
echo ""
echo "接下来只需在 Clash Verge Rev 里做 3 步即可生效："
echo "  1. 打开「订阅」页，点一下当前订阅卡片重新加载全局脚本；"
echo "  2. 顶部代理模式切到「规则 (Rule)」，保持「系统代理」开启、「TUN 模式」关闭；"
echo "  3. 退出重开一次 Antigravity 2.0（Cmd+Q），以后 Antigravity / Codex 自动走干净节点，零地区报错。"
echo ""
echo "💡 日常省流量与使用指南："
echo "  - 日常办公（飞书/阿里云/国内网站）全程保持「规则模式」自动直连，0 梯子流量消耗；"
echo "  - 看 YouTube 教程优先选大流量节点 + 1080p 画质，比 4K 省 70%+ 流量；"
echo "  - 以后换任何新机场，终端敲「agy-check」即可 10 秒标出所有干净节点；"
echo "  - 需要回滚还原随时运行：bash \"$REPO_DIR/uninstall.sh\""
echo ""

# 阶段二：仅在交互式终端询问社媒属地需求
if [[ -t 0 ]]; then
  echo "------------------------------------------------------------"
  echo "📌 [可选补充] 关于国内社媒 IP 属地（B站 / 小红书 / 抖音 / 公众号 / 微博）"
  echo "------------------------------------------------------------"
  echo "在目前的「规则模式」下，国内社媒默认走国内宽带直连："
  echo "  • 保持直连（默认）：最省梯子流量、传视频最快，但发帖/评论会显示你的国内真实省份。"
  echo "  • 开启跟随节点：电脑端发视频/发图文/评论会跟着你在 Clash 主分组选的节点显示对应地区，不暴露国内省份；"
  echo "    代价是刷这些社媒与传视频会消耗梯子流量（且注意手机端直连评论也会刷回国内属地）。"
  echo ""
  read -r -p "你在电脑端发社媒时，是否需要隐藏国内真实属地、让社媒跟着当前选的节点走？[y/N]: " NEED_SOCIAL
  if [[ "$NEED_SOCIAL" =~ ^[Yy]$ ]]; then
    echo ""
    echo "默认覆盖 5 个平台：bilibili(B站), xiaohongshu(小红书), douyin(抖音), wechat_mp(公众号/视频号), weibo(微博)"
    read -r -p "直接回车确认全部 5 个，或输入想保留的英文名（逗号分隔）: " CUSTOM_PLATS
    CUSTOM_PLATS="${CUSTOM_PLATS:-bilibili,xiaohongshu,douyin,wechat_mp,weibo}"
    python3 "$REPO_DIR/scripts/setup-clash.py" --proxy "http://127.0.0.1:${PORT}" --enable-social --platforms "$CUSTOM_PLATS"
    echo ""
    echo "✅ [阶段二完成] 社媒跟随已开启（覆盖: $CUSTOM_PLATS）。"
    echo "  - 请在 Clash「订阅」页再点一次当前订阅卡片重载生效；"
    echo "  - 以后日常办公、用 AI、发社媒全部统一保持「规则模式」即可，社媒会自动跟随你在主分组选的节点地区。"
  else
    echo ""
    echo "👌 保持国内社媒直连最省流量，配置已全部结束！"
  fi
fi
