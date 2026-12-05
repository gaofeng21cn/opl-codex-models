<p align="center">
  <img src="./Resources/AppIcon.png" alt="OPL Gateway Companion" width="128">
</p>

<h1 align="center">OPL Gateway Companion（OPL 网关助手）</h1>

<p align="center">面向 macOS 的 OPL Gateway 统一桌面伴侣：托管多协议分组 API Key、实时探测可用模型白名单、原子分发本机 5 大 AI Coding Agent 配置，并完整管理 Codex 官方/自定义模型目录（演进自 Codex Models）。</p>

<p align="center">
  <img src="https://img.shields.io/badge/license-Apache--2.0-32CD32?style=flat-square&logo=apache&logoColor=white" alt="Apache License 2.0">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-6C757D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14 或更高版本">
</p>

<p align="center">
  <a href="./README.md">English</a> | <strong>中文</strong>
</p>

> [!NOTE]
> **产品演进说明（`v0.4.x` → `v0.5.0`）**：原 **Codex Models** 已正式升级为 **OPL Gateway Companion（OPL 网关助手）**。新版本保持零本机常驻流量代理与存量兼容锚点（`CFBundleIdentifier`、Sparkle 2 原地升级与 LaunchAgent 不变），一次性打通 OPL Gateway 控制面登录、macOS 钥匙串托管、协议分组实时模型白名单探测，以及 **Codex CLI、Claude Code、DeepSeek Harness、CrommaCode、Antigravity (`agy`)** 五端无损配置分发（详见 [架构演进设计文档](./docs/architecture-opl-gateway-companion.md)）。

## 安装

推荐使用 Homebrew：

```bash
brew tap gaofeng21cn/one-person-lab
brew install --cask opl-gateway-companion
```

也可以从当前版本直接下载：

- [下载 OPL-Gateway-Companion.dmg](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest/download/OPL-Gateway-Companion.dmg)
- [下载 OPL-Gateway-Companion.dmg.sha256](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest/download/OPL-Gateway-Companion.dmg.sha256)

将两个文件保存到同一目录，打开前先校验：

```bash
cd ~/Downloads
shasum -a 256 -c OPL-Gateway-Companion.dmg.sha256
```

校验通过后，打开镜像并将 `OPL Gateway Companion.app` 拖入“应用程序”文件夹。也可以浏览 [最新发布页](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest)。

macOS 版支持双轨自动更新：应用内置基于 Sparkle 2 的自动检查与 Ed25519 签名校验更新（可在菜单栏「OPL Gateway Companion → 检查更新…」或「同步日志与设置 → 路径与系统设置」中管理）；同时下游 Homebrew Cask（`auto_updates true`）支持随时通过 `brew upgrade --cask opl-gateway-companion` 手动升级。旧名 `opl-codex-model-manager` 或 `opl-codex-models` 用户执行 `brew update` 后即可平滑迁移，原有模型与设置完整保留。

## 桌面端 4 大分区与菜单栏

主窗口采用原生 macOS SwiftUI 侧边栏四分区信息架构，并配搭基于 `OPLMacMenuBarKit` 的状态栏快捷控制面板：

1. **OPL Gateway**：支持账密登录与注销（密码仅用于换取会话令牌存入 macOS 钥匙串，绝不落盘明文密码），展示账户余额、今日与累计 Token/费用消耗；按主机名自动识别、认领或新建协议分组独立密钥（`DeepSeek`、`Codex`、`Claude`、`Gemini`、`Grok`、`AWS` 等），并按组请求 `GET /v1/models` 或 `GET /v1beta/models` 探测真实开放模型列表（离线自动 Fail-Open 保留上次缓存）。
2. **Agent 配置分发**：内置 5 张目标 Agent 卡片，支持安装状态检测、当前网关/官方订阅态识别、独立开关切换、脱敏 Diff 预览、写前自动备份 + 原子替换（敏感文件强制 `0600`）、单端/全量连通性体检（含延迟毫秒数与 ACP 模型收敛自检）以及一键还原最近备份：
   - **Codex CLI**：基于 `TOMLKit` 无损读写 `~/.codex/config.toml` 的 `[model_providers.gflab]`（含 `requires_openai_auth = true` 与 Codex 分组密钥），完整保留官方 ChatGPT 登录态（`auth.json` / Keychain）与其余配置段；`custom-models.json` 与 `models.json` 继续由「Codex 模型目录」独立维护。
   - **Claude Code**：幂等维护 `~/.claude/settings.json` 中的 `env.ANTHROPIC_BASE_URL` 与 `env.ANTHROPIC_AUTH_TOKEN`，支持一键暂停切回 Claude 官方订阅并保留 `permissions`、`hooks`、`mcpServers` 等全部未知字段。
   - **DeepSeek Harness**：无损维护 `~/.dsh/.credentials.yaml`（`0600`，`version: 1`，`refs.DEEPSEEK_API_KEY`）及已存在或标准 profile 的 `cordis.patch.yml`（`@deepseek-ai/dsh-llm-deepseek-api-key`、`reasoningEffort: high`、`contextWindow: 1048576`、`retryPolicy`、`systemPromptUpdate: in-history`），保留官方账号授权记录且不向 `desktop` 额外注入 `agent-default-model`。
   - **CrommaCode**：按真实 `accounts[]`（`version: 1`）与 `instances[]` 结构分别维护 `opl-gateway-deepseek`（配 `account.opl-gateway-deepseek.dsh.key`）和独立 `antigravity-opl-gateway` 实例（绝不覆盖原生 Google 订阅实例），生成无尾部换行的 `0600` `.key` 文件及 `0755` `agy-opl-gateway` 包装层。
   - **Antigravity (`agy`)**：复用 Gemini 分组密钥与 `~/.crommacode/bin/agy-opl-gateway` 包装脚本（注入 `GOOGLE_GEMINI_BASE_URL`、清理 `GOOGLE_API_KEY` 与冲突 GCP/Vertex 环境变量，并在 ACP 握手双向拦截下发 `session/set_config_option` 收敛过滤为 Gateway Gemini 分组实时开放的模型白名单如 `gemini-4-neon`）。
3. **Codex 模型目录**：100% 保留原有官方模型在线刷新/内置回退、自定义模型增删、推理档位编辑、官方模型上下文窗口覆盖（`modelOverrides`）与模型选择器可见性管理。
4. **同步日志与设置**：集中查看自动脱敏的网关与 Agent 分发操作日志、Codex 目录同步记录、LaunchAgent 状态、路径配置、实验性上下文管理开关与 Sparkle 2 应用更新。

### 动态模型白名单变更感知

当手动探测或 LaunchAgent 每日定时任务在联网状态下发现某协议分组上游可用模型列表发生增减时，主界面顶部与菜单栏面板会展示非侵入式提示横幅，提供 **「一键同步至受影响 Agent」** 动作，自动更新 `agy-opl-gateway`、`CrommaCode`、`DeepSeek Harness` 与 `Codex` 模型列表。后台定时探测严格只读，绝不在后台静默轮换或覆盖任何 API Key；离线时静默降级不报错。

## Windows 版本

> [!IMPORTANT]
> **发布范围**：当前 v0.5+ 的 GitHub Releases 只发布原生 macOS 版 OPL Gateway Companion，包含 OPL Gateway 登录以及向 Codex CLI、Claude Code、DeepSeek Harness、CrommaCode 和 Antigravity（`agy`）5 大 Agent 分发配置的能力，不提供 Windows `.exe`。[`windows/`](./windows/README.md) 目录保留的是早期 v0.4.2 的独立 Python/tkinter Codex 模型目录管理工具，不含 OPL Gateway 控制面与多 Agent 分发能力。Windows 用户请从 [v0.4.2 Release](https://github.com/gaofeng21cn/opl-gateway-companion/releases/tag/v0.4.2) 下载预览包，不要从 Latest Releases 查找 Windows 安装包。

<details>
<summary>高级配置与无头伴侣 CLI（<code>CodexModelSync</code>）</summary>

### 配置文件与凭据分层（`~/Library/Application Support/CodexModelManager/`）

- **`config.json`**：保存 Codex 运行时、用户目录、自定义模型源、合并目录、LaunchAgent 配置、可见性与上下文覆盖。
- **`gateway-state.json`**：仅保存非敏感网关元数据（账户概览、主机标识、脱敏密钥前缀如 `sk-18319a***`、模型缓存、待同步白名单变更与 Agent 启用开关）。会话令牌与真实 `sk-*` 密钥严格存储在 macOS Keychain（`com.onepersonlab.opl-gateway.session` 与 `com.onepersonlab.opl-gateway.group.<groupId>`）。

### 无头伴侣 CLI（`CodexModelSync`）

App 包内的 `Contents/Helpers/CodexModelSync` 完整保留原有无参数同步与 `codex_models.cli.v1` JSON 契约，并新增 `gateway` 与 `agents` 子命令（`opl_gateway.cli.v1`，全部支持 `--config` 与 `--json`）：

#### 1. OPL Gateway 与多 Agent 分发命令（`opl_gateway.cli.v1`）

```bash
# 通过 stdin 或环境变量传入密码登录（避免命令行历史暴露明文密码）
printf '%s\n' "$OPL_GATEWAY_PASSWORD" | CodexModelSync gateway login --email user@example.com --password-stdin --json

# 查看网关会话状态、分组密钥（脱敏）并刷新真实模型白名单
CodexModelSync gateway status --json
CodexModelSync gateway groups --claim-all --json
CodexModelSync gateway models --refresh --json

# 预览脱敏配置差异、原子写入已安装 Agent、执行连通体检与一键回滚备份
CodexModelSync agents plan --all --json
CodexModelSync agents apply --all --only-installed --json
CodexModelSync agents apply --target claude --disable --json
CodexModelSync agents apply --sync-model-changes --json
CodexModelSync agents doctor --all --json
CodexModelSync agents rollback --target crommacode --json
```

#### 2. Codex 模型目录管理命令（`codex_models.cli.v1`，100% 向后兼容）

```bash
CodexModelSync read --json
CodexModelSync preview remove --slug vendor-model --json
CodexModelSync remove --slug vendor-model --expected-source-digest <source_digest> --json
CodexModelSync reasoning --slug vendor-model --efforts low,high,max --default-effort high --expected-source-digest <source_digest> --json
CodexModelSync sync --json
```

### 从源码构建与发行流程

构建、测试、开发运行与双轨发行说明见 [docs/development.md](./docs/development.md)。

</details>

## 许可证

本项目采用 [Apache License 2.0](./LICENSE)。
