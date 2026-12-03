# OPL Gateway Companion 架构演进设计文档

> 本文档定义 [`opl-gateway-companion`](https://github.com/gaofeng21cn/opl-gateway-companion)（中文：**OPL 网关助手**，演进自原 **Codex Models** / `opl-codex-models`）的系统边界、控制面架构、多 Agent 原子分发契约与分阶段落地路线。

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
| **产品展示名** | `OPL Gateway Companion`（中文：`OPL 网关助手`） | `CFBundleDisplayName`、`InfoPlist.strings`、窗口标题、DMG 卷标同步更新 |
| **Homebrew Cask** | `opl-gateway-companion` | 通过 `homebrew-one-person-lab/cask_renames.json` 将 `opl-codex-model-manager` 与 `opl-codex-models` 双重映射至 `opl-gateway-companion` |
| **OPL Release Subject** | `opl-gateway-companion` | 同步 `.opl-release.json`、`release.yml` 与 `opl-release/fleet.json` |
| **Sparkle Feed URL** | `https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest/download/appcast.xml` | 老版本 `0.4.x` 访问旧 URL 通过 GitHub 301 自动跳至新 `appcast.xml` 原地升级 |
| **稳定内部兼容锚点** | `CFBundleIdentifier = com.onepersonlab.codex-model-manager`<br>`CFBundleExecutable = CodexModelManager`<br>`CodexModelManager.app` / `Codex-Models.dmg`<br>Helper `CodexModelSync`<br>LaunchAgent `com.onepersonlab.codex-model-manager.sync`<br>配置目录 `~/Library/Application Support/CodexModelManager/` | **保持不变**，确保老版本升级不丢配置、不中断 LaunchAgent、已有 `v0.4.10` 发布资产不 404 |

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

移植并适配自 `opl-dsh` 的控制面客户端（端点 `https://gateway.medopl.com/api/v1`）：

- **认证与会话刷新**：支持账密登录、access/refresh token 续期；账密登录仅换取令牌，**绝不落盘明文登录密码**。
- **macOS Keychain 凭据托管**：refresh token 与各协议分组签发的 `sk-*` Key 统一保存在 macOS Keychain（Service 按账号与分组键区分，如 `com.onepersonlab.opl-gateway.session` 与 `com.onepersonlab.opl-gateway.group.<groupId>`）；普通 `config.json` 仅存非敏感元数据（邮箱、显示名、主机标识、启用分组列表与模型缓存）。
- **分组 Key 生命周期**：读取账号 `availableGroups`（DeepSeek、Codex、Claude、Gemini、Grok、AWS 等），支持按本机主机名识别已有 Key、按需认领或新建分组 Key，以及展示账号余额与今日/累计用量。
- **实时模型白名单探测**：对已启用分组使用其独立 Key 探测上游实际开放模型（OpenAI/Anthropic 兼容分组请求 `GET /v1/models`；Gemini 原生分组请求 `GET /v1beta/models`），缓存实际返回 ID（如 Gemini 分组当前仅返回 `gemini-4-neon`），作为下游 Adapter 写入模型目录与白名单的唯一事实来源。

### 4.2 Layer 2 · 声明式 Agent Target Adapters（放入 `CodexModelCore`）

所有目标共享统一 Swift 协议契约：

- `detectInstalled()`：检测目标 CLI/App 与配置根目录是否存在；
- `planDiff(gatewayState)`：计算目标配置将变更的字段摘要（脱敏后可用于 UI 预览与 CLI `--dry-run`）；
- `applyAtomicallyWithBackup(gatewayState)`：写前自动归档目标原文件到备份目录，再以临时文件 + 原子替换写入，敏感文件强制权限 `0600`；
- `rollbackLastBackup()`：一键还原最近一次写入前快照；
- `verifyConnectivity()`：用已写入的目标配置或 Key 发起轻量 `/models` 或极短推理探针，返回明确状态码与耗时。

首批 5 大目标适配规范：

| Adapter | 目标配置路径 | 托管内容与兼容规则 |
| :--- | :--- | :--- |
| **`CodexAdapter`** | `~/.codex/config.toml`<br>`~/.codex/models.json` | 保留并整合现有官方/自定义模型目录合并、可见性与推理档位管理；基于 `TOMLKit` 无损维护 `[model_providers.gflab]` 的 `base_url = "https://gateway.medopl.com/v1"` 与 Codex 分组 Key（不覆盖 ChatGPT 官方登录态）。 |
| **`ClaudeCodeAdapter`** | `~/.claude/settings.json` | 幂等写入 `env.ANTHROPIC_BASE_URL = "https://gateway.medopl.com"` 与 `env.ANTHROPIC_AUTH_TOKEN`（Claude 分组 Key），支持一键开启/暂停网关模式以切回官方订阅，完整保留其他 `settings.json` 字段。 |
| **`DeepSeekHarnessAdapter`** | `~/.dsh/.credentials.yaml`（`0600`）<br>`~/.dsh/profiles/{desktop,web,headless,acp}/cordis.patch.yml` | 在 `refs.DEEPSEEK_API_KEY` 写入 DeepSeek 分组 Key；在各官方 profile 幂等写入原生 `@deepseek-ai/dsh-llm-deepseek-api-key`（`baseURL: https://gateway.medopl.com/v1`、`deepseek-flash`、`systemPromptUpdate: in-history`）及默认模型 `deepseek-official` / `deepseek-flash`。 |
| **`CrommaCodeAdapter`** | `~/.crommacode/model-providers.json`<br>`~/.crommacode/agents/providers.json`<br>`~/.crommacode/keys/*.key`（`0600`）<br>`~/.crommacode/bin/agy-opl-gateway` | 1) 在 `model-providers.json` 维护 `OPL Gateway` 账户节点及对应 `.key` 文件；<br>2) 在 `agents/providers.json` 维护独立 `antigravity-opl-gateway` vendor 实例及 `agent.antigravity-opl-gateway.apiKey.key`；<br>3) 生成并同步 `agy-opl-gateway` 包装脚本（注入 `GOOGLE_GEMINI_BASE_URL=https://gateway.medopl.com`，在 ACP `session/new` / `session/load` 自动切换并过滤为 Gateway Gemini 分组真实开放的模型白名单如 `gemini-4-neon`），绝不覆盖原生 Google 订阅实例。 |
| **`AgyAdapter`** | `~/.crommacode/bin/agy-opl-gateway` 或独立环境脚本 | 复用 Gemini 分组 Key 与 `GOOGLE_GEMINI_BASE_URL=https://gateway.medopl.com`，支持校验 `agy` 直接调用与 ACP 握手模型收敛。 |

### 4.3 Layer 3 · 双入口交互与后台同步

- **SwiftUI 桌面端信息架构**：侧边栏收束为 4 个主分区：
  1. **OPL Gateway**：账号登录/注销、余额与用量概览、各协议分组 Key 一览、按组刷新可用模型列表；
  2. **Agent 配置分发**：5 张目标 Agent 卡片（安装检测、当前网关/订阅状态、独立开关、差异预览、一键应用、连通性体检、还原备份）；
  3. **Codex 模型目录**：完整保留现有官方模型、自定义模型、上下文覆盖与推理档位管理；
  4. **同步日志与设置**：保留现有目录路径设置、实验功能、LaunchAgent 管理与 Sparkle 2 检查更新。
- **Companion CLI（扩展 `CodexModelSync`）**：复用同一份 `CodexModelCore`，向 Agent 与终端脚本暴露无头命令（均支持 `--json`）：
  - `CodexModelSync gateway login` / `status` / `groups`
  - `CodexModelSync agents plan` / `apply` / `doctor` / `rollback`
- **后台 LaunchAgent**：保留 `com.onepersonlab.codex-model-manager.sync` 每日同步任务；未来可扩展在联网时轻量检测 Gateway 模型清单变化并在菜单栏横幅提示，不在后台静默轮换或覆盖 Key。

---

## 5. 安全、备份与故障降级策略

- **最小权限与零明文日志**：Keychain 存储登录态与分组 Key；落盘到 Agent 原生配置中的文件（`.credentials.yaml`、`*.key`）严格设置 `0600`；同步日志与诊断输出只记录脱敏前缀（如 `sk-18319a***`），严禁记录完整密钥或密码。
- **写前原子备份**：每次写入任意目标 Agent 配置前自动生成带时间戳备份；写入失败立即回滚。
- **局部隔离与离线降级（Fail-Open）**：单个 Agent 未安装或写入失败时仅标记该目标状态，不阻断其余目标分发；Gateway 网络不可达时保留本地已有 Key 与模型缓存，绝不清空用户工作环境。

---

## 6. 分阶段实施路线

| 阶段 | 交付范围 | 验收标准 |
| :--- | :--- | :--- |
| **Phase 1：控制面核心与 CLI 闭环** | 在 `CodexModelCore` 新增 `OPLGatewayControl`、Keychain 封装与 5 大 Target Adapter；扩展 `CodexModelSync` 子命令 | `swift test` 全过（含 mock HTTP 与文件原子写入/回滚测试）；本机通过 `CodexModelSync` 完成登录、分组模型探测、五端幂等写入与连通性自检。 |
| **Phase 2：SwiftUI 控制面视图** | 新增「OPL Gateway」与「Agent 分发」两个侧栏分区，接入差异预览、单端应用、体检与还原操作 | 桌面端可交互登录、管理分组 Key、一键刷齐全部已安装 Agent，原有 Codex 模型目录与 Sparkle 更新契约零回退。 |
| **Phase 3：动态模型联动与后台感知** | Gateway 探测结果动态驱动 `CrommaCode` / `DSH` / `Codex` 模型白名单与提示横幅 | 上游 Gemini 分组增减模型后，点击刷新即可自动同步到 `agy-opl-gateway` 与 `model-providers.json`；离线场景保持原有列表不报错。 |
| **Phase 4：正式发版与 Windows 按需跟进** | 发布 `v0.5.0` Tag，验证 Sparkle 2 从旧 `0.4.x` 原地升级及 Homebrew `opl-gateway-companion` Cask 迁移；按需扩展 `windows/` 对应能力 | `release.yml` 公证签名、`appcast.xml` 回读、老版本 Sparkle 自动更新与 `brew upgrade` 全部端到端验证通过。 |

---

## 7. 参考索引

- 构建、测试与双轨发行规范：[开发与发行文档](./development.md)
- 仓库边界与发布契约：[AGENTS.md](../AGENTS.md)
- Homebrew 下游 Tap 边界：`gaofeng21cn/homebrew-one-person-lab`（`Casks/opl-gateway-companion.rb` 与 `cask_renames.json`）
- OPL Release 清单：`gaofeng21cn/opl-release`（`fleet.json` 中的 `opl-gateway-companion`）
