<p align="center">
  <img src="./Resources/AppIcon.png" alt="OPL Gateway Companion" width="128">
</p>

<h1 align="center">OPL Gateway Companion</h1>

<p align="center">Native macOS companion for OPL Gateway API keys, real-time protocol-group model discovery, atomic multi-agent configuration distribution, and Codex official/custom model catalogs (evolved from Codex Models).</p>

<p align="center">
  <img src="https://img.shields.io/badge/license-Apache--2.0-32CD32?style=flat-square&logo=apache&logoColor=white" alt="Apache License 2.0">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-6C757D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
</p>

<p align="center">
  <strong>English</strong> | <a href="./README.zh-CN.md">中文</a>
</p>

> [!NOTE]
> **Product Evolution (`v0.4.x` -> `v0.5.0`)**: `Codex Models` is now **OPL Gateway Companion** (`gaofeng21cn/opl-gateway-companion`). It unifies OPL Gateway control-plane authentication, macOS Keychain secret vaulting, real-time model whitelist probing, atomic configuration distribution across **Codex CLI**, **Claude Code**, **DeepSeek Harness**, **CrommaCode**, and **Antigravity (`agy`)**, plus the full Codex official/custom model catalog manager—without running any background HTTP/SSE proxy or clobbering official subscriptions (see [Architecture & Roadmap](./docs/architecture-opl-gateway-companion.md)).

## Install

Install with Homebrew (recommended):

```bash
brew tap gaofeng21cn/one-person-lab
brew install --cask opl-gateway-companion
```

Or download the current release directly:

- [Download OPL-Gateway-Companion.dmg](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest/download/OPL-Gateway-Companion.dmg)
- [Download OPL-Gateway-Companion.dmg.sha256](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest/download/OPL-Gateway-Companion.dmg.sha256)

Save both files to the same directory, then verify the disk image before opening it:

```bash
cd ~/Downloads
shasum -a 256 -c OPL-Gateway-Companion.dmg.sha256
```

After the checksum passes, open the disk image and drag the app into `/Applications`. You can also browse the [Latest Releases page](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest).

macOS supports dual-track updates: the app includes built-in Sparkle 2 automatic update checks and Ed25519 signature-verified updates (manage via `OPL Gateway Companion → Check for Updates…` in the menu bar or `Settings → App Updates`), while the downstream Homebrew Cask (`auto_updates true`) also supports manual upgrades anytime via `brew upgrade --cask opl-gateway-companion`.

Users who previously installed `opl-codex-model-manager` or `opl-codex-models` can run `brew update` and upgrade using `opl-gateway-companion`—Homebrew and Sparkle preserve all existing settings, `CFBundleIdentifier`, and LaunchAgent tasks in place.

## Desktop Sections & Menu Bar

OPL Gateway Companion organizes the macOS window into four focused sections alongside a unified `OPLMacMenuBarKit` menu bar item:

1. **OPL Gateway**: Sign in with your OPL Gateway account (passwords are never persisted to disk; session refresh tokens and `sk-*` keys live exclusively in macOS Keychain), view account balance and today/cumulative token usage, claim or mint host-scoped protocol-group API keys (`DeepSeek`, `Codex`, `Claude`, `Gemini`, `Grok`, `AWS`, etc.), and probe real upstream model whitelists (`GET /v1/models` and `GET /v1beta/models`) with offline Fail-Open caching.
2. **Agent Distribution**: Manage five declarative target adapters with installation detection, independent **Gateway Mode / Official Subscription** toggles, redacted file-by-file diff previews, atomic writes with timestamped backups (`0600` on sensitive files), connectivity & latency checks, and one-click backup rollback:
   - **Codex CLI**: Losslessly maintains `[model_providers.gflab]` (`base_url`, `wire_api`, `requires_openai_auth`, and Codex group key) in `~/.codex/config.toml` via `TOMLKit` while preserving official ChatGPT login state; `custom-models.json` and `models.json` stay curated by **Codex Model Catalog**.
   - **Claude Code**: Idempotently manages `env.ANTHROPIC_BASE_URL` and `env.ANTHROPIC_AUTH_TOKEN` in `~/.claude/settings.json` while preserving permissions, hooks, MCP servers, and official Claude subscriptions.
   - **DeepSeek Harness**: Losslessly updates `~/.dsh/.credentials.yaml` (`version: 1`, `0600`) and `~/.dsh/profiles/{desktop,web,headless,acp}/cordis.patch.yml` (`@deepseek-ai/dsh-llm-deepseek-api-key`, `reasoningEffort: high`, `contextWindow: 1048576`, `retryPolicy`, `systemPromptUpdate: in-history`) without touching official account grants or injecting extra `agent-default-model` into `desktop`.
   - **CrommaCode**: Maintains `opl-gateway-deepseek` in `~/.crommacode/model-providers.json` (`version: 1`, `accounts[]`) with `keys/account.opl-gateway-deepseek.dsh.key` (`0600`), plus the independent `antigravity-opl-gateway` vendor instance in `~/.crommacode/agents/providers.json` (`instances[]`, never overwriting official Google `antigravity` subscriptions), `0600` key files without trailing newlines, and `~/.crommacode/bin/agy-opl-gateway` (`0755`).
   - **Antigravity (`agy`)**: Synchronizes the `agy-opl-gateway` wrapper (injecting `GOOGLE_GEMINI_BASE_URL`, stripping `GOOGLE_API_KEY` and conflicting GCP/Vertex env vars, and performing bidirectional ACP `session/set_config_option` pinning + `configOptions`/`availableModels` filtering onto the live Gateway Gemini model whitelist such as `gemini-4-neon`).
3. **Codex Model Catalog**: Full official/custom Codex model catalog merging, search, template-based custom model creation, reasoning effort editing, official context window overrides, and per-model visibility controls.
4. **Sync Logs & Settings**: Redacted gateway/distribution audit logs (automatically scrubbed of `sk-*` keys and tokens), Codex sync logs, LaunchAgent management, path settings, experimental context management, and Sparkle 2 update controls.

### Dynamic Model Whitelist Awareness

Whenever a manual refresh or passive daily LaunchAgent check detects upstream model additions or removals in any protocol group, a non-intrusive banner appears in both the main window and menu bar with a one-click **Sync to Affected Agents** action to update `agy-opl-gateway`, `CrommaCode`, `DeepSeek Harness`, and `Codex` catalogs. Background scheduled runs are strictly read-only on Gateway endpoints—they never silently rotate or overwrite API keys, and degrade silently when offline.

## Codex Catalog Capabilities

- Inspect OpenAI official models, custom models, and the current merged catalog
- Sync the official model catalog immediately (`Cmd+Shift+R`) or via the 24-hour LaunchAgent
- Create a custom model by copying capability settings from any existing model, edit reasoning efforts (`low / medium / high / xhigh / max`), or delete custom models with automatic backups
- Set per-model visibility to **Follow Source**, **Show**, or **Hide**
- Override current or maximum context window per official model (`modelOverrides`) while keeping all other official attributes live
- Toggle experimental context management in `Settings → Experimental`

## Windows Edition

> [!IMPORTANT]
> **Release scope:** Current v0.5+ GitHub Releases publish only the native macOS OPL Gateway Companion, including OPL Gateway sign-in and distribution to Codex CLI, Claude Code, DeepSeek Harness, CrommaCode, and Antigravity (`agy`). They do not contain a Windows `.exe`. The [`windows/`](./windows/README.md) directory retains the earlier v0.4.2 standalone Python/tkinter Codex model catalog manager, which does not provide the OPL Gateway control plane or multi-agent distribution. Windows users should download the preview from the [v0.4.2 release](https://github.com/gaofeng21cn/opl-gateway-companion/releases/tag/v0.4.2), not from Latest Releases.

<details>
<summary>Advanced Configuration &amp; Companion CLI (<code>CodexModelSync</code>)</summary>

### Configuration Files (`~/Library/Application Support/CodexModelManager/`)

- **`config.json`**: Stores Codex runtime, `codexHomePath`, custom source, merged catalog, LaunchAgent paths, `visibilityOverrides`, and `modelOverrides`.
- **`gateway-state.json`**: Stores non-sensitive OPL Gateway metadata (account profile/usage snapshot, host identifier, masked key previews, cached model whitelists, pending model change diffs, and per-agent toggles). Raw refresh tokens and `sk-*` keys are stored exclusively in macOS Keychain (`com.onepersonlab.opl-gateway.session` and `com.onepersonlab.opl-gateway.group.<groupId>`).

### Companion CLI (`CodexModelSync`)

`Contents/Helpers/CodexModelSync` inside `OPL Gateway Companion.app` exposes both the new OPL Gateway / multi-agent distribution commands (`opl_gateway.cli.v1`) and the 100% backward-compatible Codex catalog commands (`codex_models.cli.v1`). All commands support `--config /path/to/config.json` and `--json`.

#### Gateway & Multi-Agent Commands (`opl_gateway.cli.v1`)

```bash
# Sign in without exposing plaintext passwords in argv (via stdin or OPL_GATEWAY_PASSWORD)
printf '%s\n' "$OPL_GATEWAY_PASSWORD" | CodexModelSync gateway login --email user@example.com --password-stdin --json

# Inspect account status, protocol groups, and real-time model whitelists
CodexModelSync gateway status --json
CodexModelSync gateway groups --claim-all --json
CodexModelSync gateway models --refresh --json

# Preview redacted diffs, atomically apply configs, run connectivity checks, or roll back backups
CodexModelSync agents plan --all --json
CodexModelSync agents apply --all --only-installed --json
CodexModelSync agents apply --target claude --disable --json
CodexModelSync agents apply --sync-model-changes --json
CodexModelSync agents doctor --all --json
CodexModelSync agents rollback --target crommacode --json
```

#### Codex Model Catalog Commands (`codex_models.cli.v1`)

```bash
CodexModelSync read --json
CodexModelSync preview add --slug vendor-model --template gpt-official --name "Vendor" --description "Hosted model" --json
CodexModelSync add --slug vendor-model --template gpt-official --name "Vendor" --description "Hosted model" --expected-source-digest <source_digest> --json
CodexModelSync reasoning --slug vendor-model --efforts low,high,max --default-effort high --expected-source-digest <source_digest> --json
CodexModelSync remove --slug vendor-model --expected-source-digest <source_digest> --json
CodexModelSync sync --json
```

### Building from Source & Release Pipeline

Build, test, local development installation, and release/CI pipeline details are documented in [docs/development.md](./docs/development.md).

</details>

## License

This project is licensed under the [Apache License 2.0](./LICENSE).
