<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/branding/opl-gateway-companion-logo-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="assets/branding/opl-gateway-companion-logo.png" />
    <img src="assets/branding/opl-gateway-companion-logo.png" alt="OPL Gateway Companion" width="128" />
  </picture>
</p>

<h1 align="center">OPL Gateway Companion</h1>

<p align="center">面向 macOS 的 OPL Gateway 桌面伴侣：统一管理多协议 API Key、Codex 模型目录与本机多 Agent 配置（演进自 Codex Models）。</p>

<p align="center">
  <img src="https://img.shields.io/badge/license-Apache--2.0-32CD32?style=flat-square&logo=apache&logoColor=white" alt="Apache License 2.0">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-6C757D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14 或更高版本">
</p>

<p align="center">
  <a href="./README.md">English</a> | <strong>中文</strong>
</p>

> [!NOTE]
> **产品演进说明（`v0.4.x` → `v0.5.0`）**：原 **Codex Models** 已正式更名为 **OPL Gateway Companion（OPL 网关助手）**。当前 `v0.4.x` 版本继续提供完整的 Codex 官方与自定义模型目录管理能力，并正按 [架构演进设计文档](./docs/architecture-opl-gateway-companion.md) 整合 OPL Gateway 登录、多协议分组 API Key 托管与本机多 Agent（Codex、Claude Code、DeepSeek Harness、CrommaCode、AGY）一键配置分发能力。

## 安装

推荐使用 Homebrew：

```bash
brew tap gaofeng21cn/one-person-lab
brew install --cask opl-gateway-companion
```

也可以从 [最新发布页](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest) 下载 `Codex-Models.dmg`，打开后将应用拖入“应用程序”文件夹。

macOS 版支持双轨自动更新：应用内置基于 Sparkle 2 的自动检查与签名校验更新（可在菜单栏「OPL Gateway Companion → 检查更新…」或「设置 → 应用更新」中管理）；同时下游 Homebrew Cask（`auto_updates true`）支持随时通过 `brew upgrade --cask opl-gateway-companion` 手动升级。

使用旧名称 `opl-codex-model-manager` 或 `opl-codex-models` 安装的用户，运行 `brew update` 后即可通过新名称升级，Homebrew 会自动迁移安装记录，原有模型和配置继续保留。

## 首次使用

打开应用，点击“使用推荐设置”即可。应用会自动：

- 在本机已发现的 Codex 中自动选择最新版本，包括独立安装和 ChatGPT 附带的版本
- 创建自定义模型源和合并模型目录
- 将模型目录写入所选 Codex 用户目录的 `config.toml`（默认 `~/.codex/config.toml`）
- 安装每 24 小时执行一次、并在 Codex 运行时文件变化时触发的后台同步任务

不需要复制配置文件，也不需要手工填写本机路径。需要沿用现有目录或任务时，可在“设置”中修改所有路径后再应用。

## 可以做什么

- 查看 OpenAI 官方模型、自定义模型和当前合并结果
- 查看最后同步时间、执行结果、Codex 版本和错误日志
- 立即同步官方模型目录
- 从任一现有模型复制能力配置，新增自定义模型
- 选中自定义模型后点击“删除模型”，或从右键菜单删除，确认后自动同步
- 在新增界面或模型详情中配置自定义模型的推理档位与默认档位
- 在应用内修改模型源、合并目录、Codex 运行时和每日任务
- 为任一模型选择“跟随来源”“显示”或“隐藏”，每日同步会保留本机选择
- 为官方模型单独设置当前或最大上下文，其他字段继续随官方更新
- 在“设置 → 实验功能”中开关实验性上下文管理，并查看配置状态与供应商支持条件

新增、删除模型或修改推理配置前，应用会备份自定义模型源；模型目录和 Codex 配置也会在改写前保留备份。

## 配置推理档位

选中自定义模型，在详情中点击“编辑推理档位”，勾选供应商实际支持的档位，并从中选择默认档位，点击“保存并同步”。例如 `GLM-5.3-Flash` 支持 `low / high / max`，可以保留默认 `high`，按任务需要在 Codex 中切换。

新增模型时会带入模板的推理配置，也可以单独调整。官方模型的推理能力随 Codex 目录同步，详情中只读展示。这里配置的是模型选项，不会检测或改变供应商实际支持的能力；打开中的 Codex 可能需要重启才能刷新菜单。

## 模型上下文从哪里来

官方模型的上下文窗口来自 Codex 官方目录。应用优先使用所选 Codex 用户目录中的文件凭据在线刷新，这样刚发布、尚未进入 Codex 内置清单的模型也能及时出现；无法刷新时使用内置清单。同步日志中的 `official_source` 记录 `refresh` 或 `bundled`，`official_fallback_reason` 说明降级原因，`codex_home` 标明本次使用的目录，不包含凭据内容。

在线目录查询在临时目录中运行，不继承 `model_catalog_json`，避免把自定义模型读回成官方模型；同时移除父进程的 Codex/OpenAI 认证环境变量，防止启动它的 shell 覆盖所选账户。当前支持所选目录的 `auth.json` 文件存储；若其 `config.toml` 使用 `keyring`、`auto` 或 `ephemeral`，会返回 `credential_store_requires_native_access` 并使用内置清单，不读取遗留 `auth.json` 或其他账户。缺少文件凭据、配置不可读、刷新失败分别返回 `file_credentials_unavailable`、`credential_configuration_unavailable`、`refresh_unavailable`。原生凭据仍由 Codex 管理；无需向 Codex Models 再录入密钥。存储模式含义见 [Codex 官方认证说明](https://learn.chatgpt.com/docs/auth#credential-storage)。

自定义模型的标准模型列表通常不提供上下文窗口，因此新增时会先复制所选模板的值，再由用户确认。图像输入能力也按模板复制，可以在保存前调整。

如需试用不同的上下文大小，选中官方模型，在详情中点击“编辑上下文覆盖”。分别勾选要修改的“当前上下文”或“最大上下文”，填写数值后“保存并同步”。例如 384K 填写 `393216`。只修改当前上下文时，最大上下文仍随官方更新；两项都勾选则分别保留本机值。

覆盖配置独立保存在本机，应用和每日任务每次都会先读取最新官方目录，再应用指定字段。模型的图像能力、推理档位和其他官方配置继续更新。取消某个勾选即可恢复该字段跟随官方；点击“全部跟随官方”后保存，即可清除该模型的上下文覆盖。详情会标明哪些上下文字段正在使用本机值。

这里调整的是 Codex 使用的上下文配置，不会增加模型或供应商实际支持的容量。

## 工作方式

```text
Codex 官方模型 ─┐
（在线刷新，    │
 失败回退内置） ├─> 合并模型目录 ─> Codex
自定义模型源 ───┘        ↑
                         └─ 每日同步与应用内立即同步
```

应用内置独立同步组件，不依赖 `jq` 或仓库中的脚本。后台任务和 GUI 使用同一套同步核心，避免出现两套合并规则。

模型详情中的“模型选择器”只覆盖可见性，不会固定或复制官方模型的上下文、图像能力或推理配置。选择“跟随来源”即可取消覆盖。更改后，已打开的 Codex 会话可能需要重新加载配置。

## 实验性上下文管理

在“设置 → 实验功能”中打开开关，会更新所选 Codex 用户目录的 `config.toml` 中的 `features.context_management.experimental_mode`，并保留其他设置和注释。更改前会自动备份。

“已开启”表示配置已写入，不代表当前会话已经启用该功能。按 [Codex 官方说明](https://learn.chatgpt.com/docs/config-file/config-reference)，这项能力目前需要符合条件的 ChatGPT 登录会话；自定义供应商仍可保存实验开关，但应用会明确显示暂未获得官方支持。应用不自动切换供应商，也不修改底层 token 预算参数。

## Windows 版本

独立的 Python/tkinter 实现位于 [windows/README.md](./windows/README.md)，支持 Windows 原生 Codex 与 WSL 后端。Windows 便携预览包与 macOS 正式版共用 [最新发布页](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest)，请按文件名选择对应系统。Windows 版目前手动同步，协议桥默认关闭，安装与使用说明见 Windows 文档。

<details>
<summary>高级配置与 Agent CLI（<code>CodexModelSync</code>）</summary>

### 配置文件（`config.json`）

应用配置保存在：

```text
~/Library/Application Support/CodexModelManager/config.json
```

普通使用不需要直接编辑这个文件。仓库中的 [Config/config.example.json](./Config/config.example.json) 只用于排查问题或自动化部署，其中不含个人路径、令牌或密钥。

- **`useBundledCatalog`**：需要手动同步和后台任务都使用所选 Codex 运行时的内置目录时，在配置中将 `useBundledCatalog` 设为 `true`。同步会直接读取内置目录并合并自定义模型，无需读取账号凭据。省略该字段或设为 `false` 时，仍优先在线刷新。
- **`codexHomePath`**：对应“设置 → 模型目录 → Codex 用户目录”，决定账号来源和 Codex 配置目标；运行时、自定义模型源及合并目录也保存在同一份配置。首次推荐设置读取当时的 `CODEX_HOME`（未设置时用 `~/.codex`）并保存为固定目录，随后 GUI、CLI 和每日任务使用相同目标，不随启动环境改变。旧配置没有该字段时继续使用 `~/.codex`。切换用户目录不会自动搬动已有模型源或合并目录，请在同一页确认这些路径后保存并应用。
- **`modelOverrides`**：按官方模型标识保存字段级覆盖，目前仅支持 `context_window` 和 `max_context_window`，未填写的字段不覆盖。例如只固定当前上下文：

```json
"modelOverrides": {
  "gpt-6-astra": { "context_window": 393216 }
}
```

自定义模型仍以自定义模型源为准，不受此配置影响。暂未出现在官方目录中的模型标识会保留，待以后出现时应用；同步日志中的 `applied_model_overrides` 记录本次生效的字段和值，`inactive_model_overrides` 记录本次未应用的模型标识。无效数值或合并后当前上下文超过最大上下文时，同步会报错并保留原目录。

### Agent 机器入口（`CodexModelSync`）

macOS App 内置的 `Contents/Helpers/CodexModelSync` 同时提供只读 `read` / `list`、`preview add|remove|reasoning` 和自定义源编辑 `add` / `remove` / `reasoning`（`update` 是推理配置编辑的别名）。省略子命令时保留原来的同步行为；所有命令支持 `--config /absolute/config.json`，`--help` 返回选项说明。

```bash
CodexModelSync read --json
CodexModelSync preview remove --slug vendor-model --json
CodexModelSync remove --slug vendor-model --expected-source-digest <source_digest> --json
CodexModelSync reasoning --slug vendor-model --efforts low,high,max --default-effort high --expected-source-digest <source_digest> --json
CodexModelSync sync --json
```

新增模型沿用界面的模板规则：`add --slug <id> --template <existing-id> --name <name> --description <text>`，可指定 `--context-window`、`--image`、`--original-image-detail` 和推理档位。先使用 `preview add` 检查候选，再传入读取结果的 `source_digest` 执行同一操作。

### `codex_models.cli.v1` JSON 协议

管理结果使用 `codex_models.cli.v1`，包含来源路径、原文字节的 SHA-256 `source_digest`、自定义模型及已有合并目录的 `catalog_digest` / `catalog_models`。写入必须带当前来源摘要；摘要变化返回 `source_conflict`，不创建备份或覆盖新内容。CLI 与 GUI 共用编辑器、备份和写锁。`preview` 不写文件，`source_saved` 只表示自定义源已保存，`sync_required: true` 表示尚需原同步服务更新 Codex 使用的目录。同步继续返回原有 `updated` / `no_change` 记录。

`--json` 下错误也输出单个 JSON，并以非零码退出。若调用中断或结果未知，先 `read` 核对当前摘要及对象，再决定后续操作；不要盲目重复修改。Agent 可在没有图形界面的环境完成这些步骤；原生 App 仍用于持续管理模型。

### 从源码构建与发行流程

构建、测试、开发安装以及 CI/发行流水线（含 `product-version.json`、Sparkle 契约校验与 Homebrew 分发）见 [docs/development.md](./docs/development.md)。

</details>

## 许可证

本项目采用 [Apache License 2.0](./LICENSE)。
