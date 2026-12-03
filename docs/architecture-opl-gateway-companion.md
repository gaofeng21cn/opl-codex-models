# OPL Gateway Companion 架构演进设计文档

> 本文档定义 [`opl-gateway-companion`](https://github.com/gaofeng21cn/opl-gateway-companion)（中文：**OPL 网关助手**，演进自原 **Codex Models** / `opl-codex-models`）的系统边界、控制面架构、多 Agent 原子分发契约与分阶段落地状态。

## 1. 背景与产品演进定位

随着 `opl-dsh` 冻结退役、本地同时使用多套 AI Coding Harness（Codex CLI、Claude Code、DeepSeek Harness 官方版、CrommaCode、Antigravity `agy`），本机配置与密钥管理出现三个长期痛点：

1. **OPL Gateway 服务端按协议分组签发独立 API Key**：DeepSeek、Codex、Claude、Gemini、Grok、AWS 等分组各自持有独立的 `sk-*` Key 与额度/计费倍率，无法在服务端合并为单把万能 Key。
2. **多 Agent 配置文件异构且分散**：同一批分组 Key 需要分别填入 `~/.codex/config.toml`、`~/.claude/settings.json`、`~/.dsh/.credentials.yaml` + `cordis.patch.yml`、`~/.crommacode/model-providers.json` + `agents/providers.json` + `keys/*.key` 以及 `agy` 网关包装层，手工维护极易漏配或遗漏模型白名单（例如 Gemini 分组当前仅开放 `gemini-4-neon`）。
3. **重型基础设施不宜重复建设**：现有 `Codex Models` 仓库已经持有完整的 macOS SwiftUI 桌面端（`CodexModelManager` + `OPLMacMenuBarKit`）、共享 Core（`CodexModelCore`）、无头伴侣 CLI（`CodexModelSync`）、`TOMLKit` 配置读写、Sparkle 2 Ed25519 自动更新、Developer ID 公证流水线、Homebrew Cask 与 LaunchAgent 后台任务。

因此，本产品由专注 Codex 目录合并的 **Codex Models** 正式升级定位为 **OPL Gateway Companion**：**集 OPL Gateway 控制面凭据托管、各协议分组可用模型探测、本机多 Agent 原子配置分发与 Codex 模型目录管理于一体的统一桌面伴侣**。

---

## 2. 命名与向后兼容契约

为保证存量用户的设置、`UserDefaults`、LaunchAgent、Sparkle 2 自动升级与 Homebrew Cask 无缝迁移，明确拆分「对外品牌与分发标识」与「内部稳定兼容锚点」：

| 维度 | 新标识 / 新值 | 兼容策略 |
| :--- | :--- | :--- |
| **GitHub 仓库** | `gaofeng21cn/opl-gateway-companion` | 由 `gaofeng21cn/opl-codex-models` 重命名，GitHub 自动保留旧 URL 301 重定向 |
| **产品展示名与应用包** | `OPL Gateway Companion.app` / `OPL-Gateway-Companion.dmg`<br>中文名：`OPL 网关助手` | `CFBundleName`、`CFBundleDisplayName`、`InfoPlist.strings`、窗口标题、`.app` 包名、DMG 文件名与卷标全面对齐产品名 |
| **Homebrew Cask** | `opl-gateway-companion` | 通过 `homebrew-one-person-lab/cask_renames.json` 将 `opl-codex-model-manager` 与 `opl-codex-models` 双重映射至 `opl-gateway-companion` |
| **OPL Release Subject** | `opl-gateway-companion` | 同步 `.opl-release.json`、`release.yml` 与 `opl-release/fleet.json` |
| **Sparkle Feed URL** | `https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest/download/appcast.xml` | 老版本 `0.4.x` / `0.5.0` 访问 URL 通过 `appcast.xml` 原地升级 |
| **稳定内部兼容锚点** | `CFBundleIdentifier = com.onepersonlab.codex-model-manager`<br>`CFBundleExecutable = CodexModelManager`<br>Helper `CodexModelSync`（应用启动自动自愈旧 LaunchAgent helper 路径）<br>LaunchAgent `com.onepersonlab.codex-model-manager.sync`<br>配置目录 `~/Library/Application Support/CodexModelManager/` | **保持不变**，确保老版本升级不丢配置、LaunchAgent 自动切至新 `.app` 路径、已有发布历史不损坏 |

---

## 3. 系统边界与反过度设计红线

1. **只做控制面分发与体检，不做常驻流量代理**：
   - 本应用只负责登录 OPL Gateway 控制面、签发/管理分组 Key、探测真实模型列表，并将配置原子写入各 Agent 的原生配置文件。
   - **禁止**在本机架设第二层常驻 HTTP/SSE 转发代理，避免对 DeepSeek 原生 Messages（Files API、`systemPromptUpdate: in-history`）或 `agy` 原生 Gemini SSE + thought signature 造成协议损耗或超时。
2. **严禁覆盖各 Agent 官方订阅登录态**：
   - OPL Gateway 配置写入必须采用增量/独立 provider 节点或独立实例方式（例如 CrommaCode 新增独立 `antigravity-opl-gateway` 实例而非覆盖原 Google 订阅），支持在官方订阅与 OPL Gateway 间无损切换与回滚。
3. **不托管与 Gateway/模型无关的全局工具状态**：
   - 不介入 MCP 服务器编排、Skills 分发或任务账本（这些继续归属各自 Agent 与 `opl-flow`）。

---

## 4. 三层目标架构设计

```text
┌───────────────────────────────────────────────────────────────────┐
│ Layer 3: SwiftUI 桌面控制面 + CodexModelSync CLI + LaunchAgent     │
└───────────────┬───────────────────────────────────┬───────────────┘
                │                                   │
┌───────────────▼───────────────┐   ┌───────────────▼───────────────┐
│ Layer 1: OPLGatewayControl    │   │ Layer 2: Agent Target Adapters │
│ - /api/v1 登录 / Refresh      │   │ - CodexAdapter (TOML + JSON)   │
│ - availableGroups & 分组 Key  │──▶│ - ClaudeCodeAdapter (JSON)     │
│ - macOS Keychain 凭据保险库   │   │ - DeepSeekHarnessAdapter (YAML)│
│ - /v1/models & /v1beta/models │   │ - CrommaCodeAdapter (JSON+Key) │
└───────────────────────────────┘   │ - AgyAdapter (CLI 网关联动)    │
                                    └───────────────────────────────┘
```

### 4.1 Layer 1 · Gateway Control Plane（`OPLGatewayControl`）

移植并对齐 `opl-dsh` 控制面契约（端点 `https://gateway.medopl.com/api/v1`）：

- **认证与会话刷新**：支持账密登录、access/refresh token 自动 401 续期与注销；账密登录仅换取令牌，**绝不落盘明文登录密码**。
- **macOS Keychain 凭据托管**：通过 `GatewaySecretStore`（`KeychainSecretStore` 真实实现与测试用 `InMemorySecretStore`）将 refresh/access token 与各协议分组签发的 `sk-*` Key 分别存入 `com.onepersonlab.opl-gateway.session` 与 `com.onepersonlab.opl-gateway.group.<groupId>`；落盘到 `~/Library/Application Support/CodexModelManager/gateway-state.json` 的内容仅存非敏感元数据（邮箱、显示名、主机标识、分组脱敏状态、模型缓存、Agent 开关与脱敏日志）。
- **分组 Key 生命周期**：向前兼容读取账号 `availableGroups`（DeepSeek、Codex、Claude、Gemini、Grok、AWS、Kiro 及未来新分组），支持按本机主机名识别已有 Key、按需认领或新建分组 Key；更新 Key（`PUT /keys/{id}`）时完整保留服务端原始未知字段（如配额、过期时间、IP/模型白名单）。
- **实时模型白名单探测**：对已启用分组使用其独立 Key 探测上游实际开放模型（OpenAI/Anthropic 兼容分组请求 `GET /v1/models`；Gemini 原生分组请求 `GET /v1beta/models`），缓存实际返回 ID 与探测时间戳，离线或异常时 Fail-Open 保留上次缓存。

### 4.2 Layer 2 · 声明式 Agent Target Adapters（放入 `CodexModelCore`）

所有目标共享统一 `AgentTargetAdapter` 协议契约与 `AtomicFileBackupEngine`：

- `detectInstalled()`：检测目标 CLI/App 与配置根目录是否存在及当前网关/官方订阅模式；
- `planDiff(context)`：计算目标配置将变更的脱敏文件摘要（供 UI 预览与 CLI `agents plan`）；
- `applyAtomicallyWithBackup(context)`：写前自动归档目标原文件与 `manifest.json` 到带时间戳备份批次目录，再以同目录临时文件 + 原子替换写入，敏感文件强制权限 `0600`（可执行脚本 `0755`），中途失败立即自动回滚；
- `rollbackLastBackup()`：一键还原最近一次写入前快照并清理新增文件；
- `verifyConnectivity(context, transport)`：发起轻量 `/models` 探针与包装脚本 ACP 收敛自检，返回明确状态码、结果摘要与耗时（ms）。

5 大目标适配规范：

| Adapter | 目标配置路径 | 托管内容与兼容规则 |
| :--- | :--- | :--- |
| **`CodexAdapter`** | `~/.codex/config.toml` (`0600`) | 基于 `TOMLKit` 无损维护 `[model_providers.gflab]`（`base_url = "https://gateway.medopl.com/v1"`、`wire_api = "responses"`、`requires_openai_auth = true`）与 Codex 分组 Key（不覆盖 ChatGPT `auth.json` / Keychain 登录态）。`custom-models.json` 与 `models.json` 继续由「Codex 模型目录」同步管线独立权威管理。 |
| **`ClaudeCodeAdapter`** | `~/.claude/settings.json` (`0600`) | 幂等写入 `env.ANTHROPIC_BASE_URL = "https://gateway.medopl.com"` 与 `env.ANTHROPIC_AUTH_TOKEN`（Claude 分组 Key），支持一键开启/暂停网关模式以切回官方订阅，完整保留其他 `settings.json` 未知字段。 |
| **`DeepSeekHarnessAdapter`** | `~/.dsh/.credentials.yaml`（`0600`）<br>`~/.dsh/profiles/{desktop,web,headless,acp}/cordis.patch.yml`（`0600`） | 在 `version: 1` 的 `refs.DEEPSEEK_API_KEY` 写入 DeepSeek 分组 Key（保留 `records` 官方登录授权）；在已存在或标准 profile 幂等写入原生 `@deepseek-ai/dsh-llm-deepseek-api-key`（`baseURL: https://gateway.medopl.com/v1`、`reasoningEffort: high`、`contextWindow: 1048576`、`retryPolicy`、`systemPromptUpdate: in-history`），在 `web`/`headless`/`acp` 维护 `agent-default-model`（不向 `desktop` 额外注入）。 |
| **`CrommaCodeAdapter`** | `~/.crommacode/model-providers.json` (`0600`)<br>`~/.crommacode/agents/providers.json` (`0600`)<br>`~/.crommacode/keys/account.opl-gateway-deepseek.dsh.key`（`0600`，无尾部换行）<br>`~/.crommacode/keys/agent.antigravity-opl-gateway.apiKey.key`（`0600`，无尾部换行）<br>`~/.crommacode/bin/agy-opl-gateway`（`0755`） | 1) 在 `model-providers.json`（`version: 1`、`accounts[]`）按实际格式维护 `opl-gateway-deepseek`（`auth: "api_key"`、`runtimes.dsh`）与 `account.opl-gateway-deepseek.dsh.key`；<br>2) 在 `agents/providers.json`（`instances[]`）维护独立 `antigravity-opl-gateway`（`kind: "vendor"`、`values.{authMethod,permissionMode,binaryPath}`）与 `agent.antigravity-opl-gateway.apiKey.key`；<br>3) 生成并同步 `agy-opl-gateway` 包装脚本（注入 `GOOGLE_GEMINI_BASE_URL=https://gateway.medopl.com`、清理 `GOOGLE_API_KEY` 与 GCP 冲突变量，并在 ACP 握手自动下发 `session/set_config_option` 收敛过滤为 Gemini 实时开放白名单），绝不覆盖原生 Google 订阅实例。 |
| **`AgyAdapter`** | `~/.crommacode/bin/agy-opl-gateway`（`0755`）<br>`~/.crommacode/keys/agent.antigravity-opl-gateway.apiKey.key`（`0600`）<br>`~/.crommacode/env/agy-opl-gateway.sh`（`0600`） | 复用 Gemini 分组 Key 与 `agy-opl-gateway` 网关包装层，清理 `GOOGLE_API_KEY` 与 GCP/Vertex 冲突环境变量，提供安装检测、白名单/脚本同步、差异预览及直连/ACP 双向模型收敛连通性体检。 |

### 4.3 Layer 3 · 双入口交互与后台同步

- **SwiftUI 桌面端信息架构与菜单栏**：侧边栏收束为 4 个主分区，并配搭 `OPLMacMenuBarKit` 菜单栏面板与顶部动态白名单更新提示横幅：
  1. **OPL Gateway**：账号登录/注销、余额与今日/累计用量概览、各协议分组脱敏 Key 管理、单组/全量刷新真实可用模型白名单；
  2. **Agent 配置分发**：5 张目标 Agent 卡片（安装检测、当前网关/订阅状态、独立开关、脱敏 Diff 预览弹窗、单端应用、顶部「一键同步全部已安装 Agent」、单端/全部连通性体检与耗时、还原最近备份）；
  3. **Codex 模型目录**：完整保留现有官方模型、自定义模型、上下文覆盖与推理档位管理；
  4. **同步日志与设置**：集中展示自动脱敏网关/分发日志、Codex 同步日志、目录路径设置、实验功能、LaunchAgent 管理与 Sparkle 2 检查更新。
- **Companion CLI（扩展 `CodexModelSync`）**：复用同一份 `CodexModelCore`，100% 保持既有无参数同步及 `codex_models.cli.v1` JSON 契约向后兼容，并新增 `opl_gateway.cli.v1` 子命令（均支持 `--json`）：
  - `CodexModelSync gateway login`（支持环境变量或 `--password-stdin`）/ `logout` / `status` / `groups` / `models`
  - `CodexModelSync agents plan` / `apply`（支持 `--target <id>`、`--all`、`--only-installed`、`--sync-model-changes`、`--enable` / `--disable`）/ `doctor` / `rollback`
- **后台 LaunchAgent**：保留 `com.onepersonlab.codex-model-manager.sync` 每日同步任务；已配置网关时联网执行轻量只读探测并记录模型变更事件（`pendingModelChanges`）供桌面端与菜单栏横幅提示，严禁在后台静默轮换或覆盖任何 API Key；离线时静默降级不报错。

---

## 5. 安全、备份与故障降级策略

- **最小权限与零明文日志**：Keychain 存储登录态与分组 Key；落盘到 Agent 原生配置中的敏感文件严格设置 `0600`；同步日志、错误输出与诊断信息统一经 `GatewayRedaction` 过滤，只记录脱敏前缀（如 `sk-18319a***`），严禁记录完整密钥或密码。
- **写前原子备份**：每次写入任意目标 Agent 配置前自动生成带时间戳快照与备份清单；写入或权限设置中途失败立即自动回滚。
- **局部隔离与离线降级（Fail-Open）**：单个 Agent 未安装或写入失败时仅标记该目标状态，不阻断其余目标分发；Gateway 网络不可达时保留本地已有 Key 与模型缓存，绝不清空用户工作环境。

---

## 6. 分阶段实施路线与完成状态

| 阶段 | 交付范围 | 状态 | 验收标准 |
| :--- | :--- | :--- | :--- |
| **Phase 1：控制面核心与 CLI 闭环** | 在 `CodexModelCore` 新增 `OPLGatewayControl`、Keychain 封装与 5 大 Target Adapter；扩展 `CodexModelSync` 子命令 | ✅ 已完成 | `swift test` 全过（含 mock HTTP、5 大 Adapter 原子写入/回滚/0600 权限与 ACP 过滤测试）；支持通过 `CodexModelSync` 无头管理网关与五端配置。 |
| **Phase 2：SwiftUI 控制面视图与菜单栏** | 升级为「OPL Gateway」「Agent 配置分发」「Codex 模型目录」「同步日志与设置」4 分区及 `OPLMacMenuBarKit` 菜单栏面板 | ✅ 已完成 | 桌面端可交互登录、管理分组 Key、预览脱敏 Diff、一键同步全部已安装 Agent、执行连通体检与还原备份；原有 Codex 模型目录与 Sparkle 2 更新契约零回退。 |
| **Phase 3：动态模型联动与后台感知** | Gateway 探测结果动态计算白名单变更摘要，驱动顶部/菜单栏更新横幅与 LaunchAgent 联网只读探测 | ✅ 已完成 | 上游分组增减模型后展示非侵入式提示横幅，支持一键同步至 `agy-opl-gateway`、`CrommaCode`、`DeepSeek Harness` 与 `Codex`；离线场景 Fail-Open 保持原缓存不报错。 |
| **Phase 4：正式发版与 Windows 按需跟进** | 本机试跑验收后发布 `v0.5.0` Tag，验证 Sparkle 2 从旧 `0.4.x` 原地升级及 Homebrew `opl-gateway-companion` Cask 迁移；按需扩展 `windows/` | ⏳ 待本机试跑后触发 | `release.yml` 公证签名、`appcast.xml` 回读、老版本 Sparkle 自动更新与 `brew upgrade` 全部端到端验证通过。 |

---

## 7. 参考索引

- 构建、测试与双轨发行规范：[开发与发行文档](./development.md)
- 仓库边界与发布契约：[AGENTS.md](../AGENTS.md)
- Homebrew 下游 Tap 边界：`gaofeng21cn/homebrew-one-person-lab`（`Casks/opl-gateway-companion.rb` 与 `cask_renames.json`）
- OPL Release 清单：`gaofeng21cn/opl-release`（`fleet.json` 中的 `opl-gateway-companion`）
