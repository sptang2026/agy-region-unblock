# agy-region-unblock

> **一键解决 Google Antigravity 2.0 / CLI (`agy`) 地区限制报错与必须开 TUN 模式痛点（macOS + Clash Verge Rev）**
>
> Fix `LOCATION_NOT_ELIGIBLE` (403), `User location is not supported for the API use` (400), `Agent execution terminated due to error`, and enable No-TUN proxy mode for Google Antigravity, Codex, and Claude Code.

---

## TL;DR（30 秒看懂核心原理与解法）

你的 Google 账号已经是美区/可用区，挂了台湾、日本、新加坡节点却依然用不了 Antigravity，根源通常有两点：
1. **关掉 TUN 就连不上**：Antigravity 2.0 后台核心 `language_server` 与终端 `agy` 是 Go 程序，只认环境变量 `HTTP_PROXY` / `HTTPS_PROXY`，不认 macOS 系统代理开关，关 TUN 后直连国内导致超时或暴露大陆 IP。
2. **挂日/台/新节点仍报地区限制**：普通共享机场节点出口 IP 常被 Google 定位库错标为 `China`（送中）或 `Iran`（伊朗），直接触发 `400 User location is not supported`。

**本仓库提供零额外花钱、零第三方依赖、一键可回滚的闭环方案：**
- 自动配齐 macOS 终端 + 桌面端（LaunchAgent）+ IDE 免 TUN 代理环境变量；
- 自带 `agy-check` 并发体检工具，10 秒扫出你机场里哪些节点干净、哪些送中/变伊朗；
- 在你本机免费申请一份个人独享 Cloudflare WARP 凭证，自动生成 Clash Verge Rev 全局分流脚本（`🤖 Antigravity & AI` 自动容灾 + 美区免费 WARP 洗白兜底），换任何机场自动生效；
- 解决完核心问题后，按需询问是否开启国内社媒（B站/小红书/抖音/公众号/微博）属地跟随。

---

## 适用报错对照表

如果你遇到以下任意一种情况，本仓库可直接解决：

| 你看到的报错 / 症状 | 真实病因 | 本仓库解法 |
| :--- | :--- | :--- |
| `PERMISSION_DENIED (code 403): Your location is not eligible for this service at this time. Detected location: CN / HK` | 关 TUN 漏出大陆真实 IP，或机场共享节点出口 IP 被 Google 标为 `CN` / `HK` | 免 TUN 环境变量 + `agy-check` 筛出干净节点 + 美区免费 WARP 洗白兜底 |
| `FAILED_PRECONDITION (code 400): User location is not supported for the API use.` | 出口 IP 落入 Google 封禁区（如被送中或识别为伊朗） | Clash 规则模式下，AI 域名自动锁死走干净容灾分组 |
| `Agent execution terminated due to error.`（Antigravity 2.0 桌面端） | 切换了脏节点或切换节点时长连接未重置 | 规则分流锁定干净出口 + 重开一次客户端清旧连接 |
| 必须挂香港 + 开 TUN 才能连 Antigravity，导致 Codex / 其他 Agent 无法同时用 | Codex 配了局部代理变量可免 TUN，Antigravity 缺全局代理环境变量 | 统一打通终端与桌面端 `127.0.0.1:<端口>` 变量，关 TUN 后多 Agent 同时运行 |

---

## 使用前必须确认的 3 个前提

1. **已自备可用的代理订阅**（科学上网服务，本仓库不提供任何 VPN 订阅）。
2. **已安装 macOS 版 [Clash Verge Rev](https://github.com/clash-verge-rev/clash-verge-rev)** 并已导入你的订阅。
3. **Google 账号归属地本身位于官方支持区**（如美国、日本、新加坡、台湾等；可在 [Google 服务条款](https://policies.google.com/terms) 底部查看当前归属地）。

---

## 快速开始（两种方式任选其一，底层完全一致）

### 方式一：交给任意本地 AI Agent 全自动施工（推荐，零基础首选）

支持所有具备本机终端与文件权限的 Agent：**Antigravity、Claude Code、Codex、Cursor、WorkBuddy、Trae、Cline、Kiro** 等。
> 哪怕你现在因地区限制打不开 Antigravity，也可以直接把下面这段话发给手头能打开的 **WorkBuddy / Trae / Claude Code / Codex**，让它帮你把 Antigravity 救活！

直接复制下面这段话发给你的本地 Agent：

```text
请先克隆或读取 GitHub 仓库 https://github.com/sptang2026/agy-region-unblock ，严格按照仓库里的 AGENTS.md 分两阶段帮我配置：
1. 第一阶段先解决我的 Antigravity 免 TUN 代理和地区限制问题并做完验证；
2. 第一阶段确认解决后，再按 AGENTS.md 第二阶段跟我解释并确认是否需要配置国内社媒属地跟随。
全程不要断掉我当前的代理连接。
```

*(注：纯网页/手机端聊天 AI 如豆包网页版没有操作本机终端的权限，请直接使用下方「方式二」的一行命令。)*

---

### 方式二：在 macOS 终端复制一行命令运行（无需 AI，10 秒搞定）

打开 macOS 自带的「终端（Terminal）」，粘贴下面这行回车，按中文提示走完即可：

```bash
git clone https://github.com/sptang2026/agy-region-unblock.git ~/.agy-region-unblock-repo && bash ~/.agy-region-unblock-repo/setup.sh
```

脚本会严格按两阶段运行：
1. **阶段一（核心必做）**：自动备份原始配置 → 探测本机 Clash 端口 → 配置免 TUN 环境变量 → 并发体检你的节点 → 免费申请你个人独享的 Cloudflare WARP 凭证 → 生成 Clash 全局脚本 → 明确提示 **「✅ 核心问题已解决」** 与日常省流量指引。
2. **阶段二（可选询问）**：先解释国内社媒默认直连与跟随节点的利弊，再询问你是否需要隐藏国内真实属地；不需要则直接结束，需要则按你确认的平台清单自动生效。

---

## 日常怎么用最省心、最省流量？

- **永远保持 Clash 顶部为「规则（Rule）」模式 + 开启「系统代理」+ 关闭「TUN 模式」**。
- **日常办公（飞书 / 阿里云 / 国内网站）**：规则模式下自动走国内宽带直连，**0 梯子流量消耗**，比全局模式日常省 60%~80% 流量。
- **Antigravity / Codex / Claude Code**：后台自动走最顶部的 **`🤖 Antigravity & AI` → `⚡ AI 自动优选(防断)`**，干净节点轮换 + 美区免费 WARP 兜底，完全不用手动切来切去。
- **看 YouTube 视频教程**：在主分组选延迟低、大流量包节点，画质选 1080p 比 4K 省 70% 以上流量。
- **以后换了新机场订阅**：导入 Clash Verge Rev 后全局脚本自动继承生效；在终端敲一行 **`agy-check`**，10 秒钟标出新机场里全部 🟢 干净节点和 🔴 送中/伊朗禁区节点：

```bash
agy-check          # 体检当前激活的订阅
agy-check --all    # 一次性体检 Clash Verge 中所有已导入的订阅
```

---

## 常见问题（FAQ）

### 为什么我的 Google 账号已经是美区，挂日本 / 台湾 / 新加坡节点依然提示 `User location is not supported`？
Google 对 Antigravity 做「账号归属地 + 当前出口 IP」双重校验。大量共享机场节点的 IP 曾被国内用户高频访问并上报定位，导致 Google 地理库将这些 IP 错标为 `China`（俗称“送中”）甚至 `Iran`（伊朗）。运行 `agy-check` 即可一眼揪出这些脏节点，Clash 全局脚本会自动屏蔽它们并优先走干净节点或美区免费 WARP 洗白通道。

### 为什么关掉 TUN 模式后 Codex 能用，Antigravity 2.0 却连不上？
Codex 或其他工具常在 `.env` 里配置了 `HTTP_PROXY` 环境变量，而 Antigravity 2.0 后端进程 `language_server` 与 `agy` CLI 底层走 Go 标准库 `httpproxy.FromEnvironment`，默认忽略 macOS 的系统代理开关，只读取环境变量。运行本仓库的 `install-env.sh` 写入终端与 macOS `LaunchAgent` 环境变量后即可彻底免 TUN。

### 换一家更便宜的新机场后，这套配置还会生效吗？
会。本仓库写入的是 Clash Verge Rev 的**全局扩展脚本（`Script.js`）**，与单个机场订阅完全解耦。导入任何新机场后自动生效；若新机场几乎所有节点都被标脏，点开 `🤖 Antigravity & AI` 手动选中 **`🛡️ Cloudflare WARP (美区免费洗白)`** 即可借免费美区 WARP 出口洗白通过。

### Cloudflare WARP 凭证安全吗？会不会跟别人共用？
绝对不会共用。`setup-clash.py` 在你自己的电脑上现场生成 X25519 密钥对并直接向 Cloudflare 官方接口免费注册，私钥仅保存在你的本机（权限 `chmod 600`），本仓库不包含任何硬编码密钥或私人订阅信息。

---

## 一键无痕还原

随时可以恢复到安装前的原始状态（自动还原备份的 `Script.js`、`settings.json` 并清理代理环境变量与 LaunchAgent）：

```bash
bash ~/.agy-region-unblock-repo/uninstall.sh
```

---

## 仓库目录结构

```text
agy-region-unblock/
├── README.md                 # 使用指南、报错对照表与 FAQ
├── AGENTS.md                 # 全本地 Agent 通用两阶段施工 SOP
├── CLAUDE.md                 # Claude Code 自动发现入口
├── llms.txt                  # AI 搜索与索引清单
├── setup.sh                  # macOS 终端一键安装入口（含两阶段交互）
├── uninstall.sh              # 一键无痕还原
├── scripts/
│   ├── install-env.sh        # 自动探测端口并配置免 TUN 环境变量
│   ├── setup-clash.py        # 现场申请个人 WARP + 生成通用 Clash 全局 Script.js
│   └── agy-check             # 零第三方依赖的一键节点体检工具
└── LICENSE                   # MIT License
```
