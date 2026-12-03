# 开发与发行

本文面向维护者，负责源码验证、架构分层与交付流程；用户安装与使用见 [README](../README.md) / [中文说明](../README.zh-CN.md)，
多协议 API Key 托管与多 Agent 原子分发架构见 [OPL Gateway Companion 架构演进设计文档](./architecture-opl-gateway-companion.md)。
版本唯一真相由 [`product-version.json`](../product-version.json) 持有，`Package.swift`
持有依赖与目标，[`script/`](../script) 持有本地构建与打包脚本，`.github/workflows/`
持有 CI 与发行流水线。

## 模块结构

- **`Sources/CodexModelCore`**：GUI 与 CLI 共享核心库：
  - **控制面与保险库**：`OPLGatewayControl`（对接 `/api/v1` 登录、续期、余额用量、分组密钥认领/签发/保留未知字段更新，以及 `/v1/models` 与 `/v1beta/models` 实时模型探测与离线 Fail-Open 缓存）、`GatewaySecretStore`（macOS `Security.framework` `KeychainSecretStore` 与测试用 `InMemorySecretStore`）、`GatewayRedaction`（全局 `sk-*` 与 Token 脱敏过滤）。
  - **多 Agent 声明式适配器**：`AgentTargetProtocol`（`AtomicFileBackupEngine` 写前快照备份、`0600`/`0755` 权限收敛、失败自动回滚与 `AgentDistributionOrchestrator` 局部故障隔离）及五大目标实现（`CodexAdapter`、`ClaudeCodeAdapter`、`DeepSeekHarnessAdapter`、`CrommaCodeAdapter`、`AgyAdapter`）。
  - **Codex 目录与 CLI 路由**：`CatalogSyncService`、`CustomModelEditor`、`CatalogCommand`（保持 `codex_models.cli.v1` 100% 兼容）与 `GatewayAgentCommand`（`opl_gateway.cli.v1` 的 `gateway` / `agents` 无头命令及 LaunchAgent 联网只读模型变更探测）。
- **`Sources/CodexModelManager`**：macOS 原生 SwiftUI 桌面端与 `OPLMacMenuBarKit` 菜单栏面板（`OPL Gateway`、`Agent 配置分发`、`Codex 模型目录`、`同步日志与设置` 四大主分区及动态模型白名单变更提示横幅）。
- **`Sources/CodexModelSync`**：内嵌于 `Contents/Helpers/CodexModelSync` 的无头伴侣 CLI 与 LaunchAgent 执行入口。
- **`Tests/CodexModelManagerTests`**：在隔离临时目录、Mock HTTP Transport 与 `InMemorySecretStore` 中运行的完整单元与端到端沙盒测试（严禁读写本机真实 `~/.codex`、`~/.claude`、`~/.dsh`、`~/.crommacode` 或真实 Keychain）。

## 本地验证与开发运行

需要 macOS 14+、Xcode 或 Command Line Tools 与 Swift 5.10+：

```bash
swift test
./script/verify_sparkle_contract.sh
./script/build_app.sh --configuration release --output "dist/OPL Gateway Companion.app"
./script/verify_sparkle_contract.sh "dist/OPL Gateway Companion.app"
```

> 提示：若切换分支或升级工具链后 SwiftPM `.build` 缓存出现旧路径报错，可先执行 `rm -rf .build` 再运行上述验证命令。

`Package.swift` 通过 SwiftPM 解析 `TOMLKit`、`Sparkle` 2 与 `OPLMacMenuBarKit` 依赖；`verify_sparkle_contract.sh`
验证 Sparkle feed URL（`releases/latest/download/appcast.xml`）、`OPLAppUpdater`、
`SUPublicEDKey`、内嵌 `Sparkle.framework` XPC 签名与 `@executable_path/../Frameworks` rpath 契约。

本地安装并启动开发版进行交互试跑验收：

```bash
./script/build_and_run.sh --verify
```

该命令停止旧开发进程，生成临时签名包到 `~/Applications/OPL Gateway Companion Dev.app`，
并验证主进程与内置 `CodexModelSync` helper 运行。Windows 端测试与构筑入口位于
`windows/`，由 `.github/workflows/windows.yml` 与 `windows-preview.yml` 维护。

## 发行流程

- **macOS 自动发行**（`.github/workflows/release.yml`）：更新 `product-version.json` 合并入 `main` 并推送匹配的 `v<version>` Annotated Tag 后，先核对祖先关系与现有 Release，再调用
  `gaofeng21cn/opl-release/.github/workflows/reusable-macos-sparkle-release.yml@v1` 执行
  通用二进制构筑（`--universal`）、Developer ID 签名、App/DMG 公证装订、`appcast.xml`
  Ed25519 签名与公开发布回读校验；`release.yml` 仅发布精确的 `OPL-Gateway-Companion.dmg`、
  `.sha256` 与 `appcast.xml`。
- **本地离线打包**（调试用）：`SIGNING_IDENTITY=... TEAM_ID=... APPLE_NOTARY_PROFILE=... ./script/release.sh X.Y.Z`
  构筑并公证通用 DMG 到 `dist/`。
- **Homebrew 分发与原地升级兼容**：`homebrew-one-person-lab` 的 `Casks/opl-gateway-companion.rb` 开启
  `auto_updates true` 并与 GitHub Release + Sparkle 2 自动更新协同工作（`cask_renames.json`
  将旧安装名 `opl-codex-model-manager` 与 `opl-codex-models` 自动迁移至 `opl-gateway-companion`）。
  应用包与 DMG 对外统一使用 `OPL Gateway Companion.app` / `OPL-Gateway-Companion.dmg`；内部 bundle ID（`com.onepersonlab.codex-model-manager`）、可执行文件名（`CodexModelManager`）、helper（`CodexModelSync`）、LaunchAgent（`com.onepersonlab.codex-model-manager.sync`，应用启动时自动自愈旧 `.app` 路径）与配置目录（`~/Library/Application Support/CodexModelManager/`）保持稳定，确保旧版无损升级。
