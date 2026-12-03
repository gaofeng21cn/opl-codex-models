<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/branding/opl-gateway-companion-logo-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="assets/branding/opl-gateway-companion-logo.png" />
    <img src="assets/branding/opl-gateway-companion-logo.png" alt="OPL Gateway Companion" width="128" />
  </picture>
</p>

<h1 align="center">OPL Gateway Companion</h1>

<p align="center">Native macOS companion for OPL Gateway API keys, Codex official/custom model catalogs, and local AI coding agents (evolving from Codex Models).</p>

<p align="center">
  <img src="https://img.shields.io/badge/license-Apache--2.0-32CD32?style=flat-square&logo=apache&logoColor=white" alt="Apache License 2.0">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-6C757D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
</p>

<p align="center">
  <strong>English</strong> | <a href="./README.zh-CN.md">中文</a>
</p>

> [!NOTE]
> **Product Evolution (`v0.4.x` -> `v0.5.0`)**: `Codex Models` has been renamed to **OPL Gateway Companion** (`gaofeng21cn/opl-gateway-companion`). Current `v0.4.x` releases provide the complete Codex official/custom model catalog manager described below, while unifying OPL Gateway protocol-group API key provisioning and configuration distribution across Codex, Claude Code, DeepSeek Harness, CrommaCode, and AGY (see [Architecture & Roadmap](./docs/architecture-opl-gateway-companion.md)).

## Install

Install with Homebrew (recommended):

```bash
brew tap gaofeng21cn/one-person-lab
brew install --cask opl-gateway-companion
```

Or download `Codex-Models.dmg` from [Latest Releases](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest), open the disk image, and drag the app into `/Applications`.

macOS supports dual-track updates: the app includes built-in Sparkle 2 automatic update checks and signature-verified updates (manage via `OPL Gateway Companion → Check for Updates…` in the menu bar or `Settings → App Updates`), while the downstream Homebrew Cask (`auto_updates true`) also supports manual upgrades anytime via `brew upgrade --cask opl-gateway-companion`.

Users who previously installed the old cask names `opl-codex-model-manager` or `opl-codex-models` can run `brew update` and upgrade using the new name—Homebrew automatically migrates the installation record while preserving your existing models and settings.

## First Run

Open the app and click **Use Recommended Settings**. OPL Gateway Companion automatically:

- Selects the newest Codex installation detected on your Mac (including standalone installs and ChatGPT desktop bundled builds)
- Creates the custom model source file and merged model catalog
- Writes the merged catalog path into `config.toml` inside the selected Codex home directory (default `~/.codex/config.toml`)
- Installs a background sync task that runs every 24 hours and triggers whenever Codex runtime files change

No manual config copying or path entry is needed. If you want to keep existing directories or launch tasks, adjust all paths in Settings before applying.

## Key Capabilities

- Inspect OpenAI official models, custom models, and the current merged catalog
- View last sync timestamp, sync outcome, Codex version, and error logs
- Sync the official model catalog immediately
- Create a custom model by copying capability settings from any existing model
- Delete custom models via **Delete Model** or the context menu (auto-syncs after confirmation)
- Configure supported reasoning efforts and default reasoning effort for custom models during creation or in model details
- Change the model source, merged catalog, Codex runtime, and daily sync task directly in-app
- Set per-model visibility to **Follow Source**, **Show**, or **Hide** (preserved across daily syncs)
- Override current or maximum context window per official model while all other fields continue tracking official updates
- Toggle experimental context management in `Settings → Experimental` and inspect configuration status and provider support conditions

Before adding, deleting, or editing reasoning settings on custom models, the app backs up the custom model source; the merged catalog and Codex `config.toml` are also backed up before rewriting.

## Configuring Reasoning Effort

Select a custom model, click **Edit Reasoning Efforts…** in details, check the efforts supported by your provider, select a default effort, and click **Save & Sync**. For example, `GLM-5.3-Flash` supports `low / high / max` and can keep `high` as the default while letting you switch per task inside Codex.

Newly added custom models inherit reasoning settings from the chosen template and can be adjusted before saving. Official models sync reasoning capabilities from the Codex catalog and are shown read-only in details. These settings configure the model options exposed to Codex—they do not probe or alter actual provider capabilities, and an already-open Codex session may need a restart to refresh its model menu.

## Context Windows & Overrides

Official models get their context windows from the Codex official catalog. The app prefers refreshing online using file-backed credentials in the selected Codex home directory so newly released models appear before reaching Codex's bundled catalog, falling back to the bundled catalog when refresh is unavailable. Sync logs record `official_source` (`refresh` or `bundled`), `official_fallback_reason` when falling back, and `codex_home` for the directory used—never credential contents.

Online catalog lookups run in an isolated temporary directory without inheriting `model_catalog_json` (preventing custom models from feeding back as official models) and strip parent Codex/OpenAI authentication environment variables so the launching shell never overrides the selected account. File-backed `auth.json` storage in the selected home directory is supported; if its `config.toml` uses `keyring`, `auto`, or `ephemeral`, sync logs `credential_store_requires_native_access` and falls back to the bundled catalog without reading legacy `auth.json` or other accounts. Missing file credentials, unreadable config, and refresh failures report `file_credentials_unavailable`, `credential_configuration_unavailable`, and `refresh_unavailable`, respectively. Native credentials remain managed by Codex—do not enter API keys into Codex Models. See [Codex Credential Storage Docs](https://learn.chatgpt.com/docs/auth#credential-storage) for storage mode details.

Standard model lists for custom models usually omit context windows, so adding a custom model copies the chosen template's values (along with image input capability) for you to confirm or adjust before saving.

To test a different context window on an official model, select it and click **Edit Context Overrides…** in details. Check **Current Context** and/or **Max Context**, enter the token count (for example, `393216` for 384K), and click **Save & Sync**. Overriding only Current Context leaves Max Context tracking official updates; checking both keeps local values for both.

Overrides are stored separately on disk: every sync reads the latest official catalog first and applies only the specified fields while image input, reasoning efforts, and other official attributes continue updating. Uncheck a field to revert it to official updates, or click **Follow Official for All** and save to clear every context override on that model. Model details indicate which context fields use local overrides.

Context overrides only adjust the configuration used by Codex; they do not increase the capacity actually supported by a model or provider.

## How Sync Works

```text
Codex Official Catalog ─┐
(online refresh,        │
 bundled fallback)      ├─> Merged Model Catalog ─> Codex
Custom Model Source ────┘          ↑
                                   └─ Daily Sync & In-App Sync Now
```

The app embeds a standalone sync component with no dependency on `jq` or repository scripts. Both the background task and the GUI use the same sync core so merge rules never diverge.

The **Model Picker** selector in model details overrides visibility only—it never freezes or duplicates an official model's context window, image capability, or reasoning settings. Choose **Follow Source** to remove the override. Already-open Codex sessions may need to reload configuration after changes.

## Experimental Context Management

Turning on the switch in `Settings → Experimental` updates `features.context_management.experimental_mode` in the selected Codex home's `config.toml` while preserving other settings and comments, with an automatic backup before writing.

"Enabled" indicates the setting has been written to `config.toml`, not that the active session has enabled the feature. Per the [Codex Config Reference](https://learn.chatgpt.com/docs/config-file/config-reference), this capability currently requires an eligible ChatGPT login session. Custom providers can still save the experimental toggle, though the app explicitly shows that official support is not yet available. Codex Models never switches providers automatically or modifies underlying token budget parameters.

## Windows Edition

A standalone Python/tkinter implementation is available in [windows/README.md](./windows/README.md), supporting both native Windows Codex and WSL backends. Windows portable preview packages share the [Latest Releases](https://github.com/gaofeng21cn/opl-gateway-companion/releases/latest) page with macOS releases—choose the asset matching your platform. The Windows edition currently uses manual sync and keeps the protocol bridge disabled by default; see the Windows README for installation and usage details.

<details>
<summary>Advanced Configuration &amp; Agent CLI (<code>CodexModelSync</code>)</summary>

### Configuration File (`config.json`)

App settings are stored at:

```text
~/Library/Application Support/CodexModelManager/config.json
```

Everyday users do not need to edit this file directly. [Config/config.example.json](./Config/config.example.json) in the repository is provided only for troubleshooting or automated provisioning and contains no personal paths, tokens, or keys.

- **`useBundledCatalog`**: Set to `true` when both manual sync and background tasks should use the selected Codex runtime's bundled catalog directly without reading account credentials. When omitted or `false`, online refresh remains preferred.
- **`codexHomePath`**: Corresponds to `Settings → Model Catalog → Codex User Directory`, determining the account source and target Codex `config.toml`; runtime, custom model source, and merged catalog paths live in the same config file. First-run recommended setup reads `CODEX_HOME` at setup time (defaulting to `~/.codex` when unset) and pins it so the GUI, CLI, and daily task target the same directory regardless of launch environment. Legacy configs without this field continue using `~/.codex`. Switching `codexHomePath` does not automatically move existing custom source or merged catalog files—verify those paths on the same settings tab before saving and applying.
- **`modelOverrides`**: Stores field-level overrides keyed by official model slug; currently supports `context_window` and `max_context_window` (omitted fields stay un-overridden). Example pinning only current context:

```json
"modelOverrides": {
  "gpt-6-astra": { "context_window": 393216 }
}
```

Custom models continue to be governed by the custom model source and are unaffected by `modelOverrides`. Slugs not yet present in the official catalog are preserved and applied when they appear; sync logs record `applied_model_overrides` for applied fields and values, and `inactive_model_overrides` for slugs not matched in that run. Invalid numeric values or a merged `context_window` exceeding `max_context_window` fail sync and preserve the existing catalog.

### Agent CLI (`CodexModelSync`)

`Contents/Helpers/CodexModelSync` inside the macOS app bundle provides read-only `read` / `list`, dry-run `preview add|remove|reasoning`, and custom source editing via `add` / `remove` / `reasoning` (`update` is an alias for `reasoning`). Omitting a subcommand preserves the legacy sync behavior; all commands support `--config /absolute/config.json`, and `--help` prints option details.

```bash
CodexModelSync read --json
CodexModelSync preview remove --slug vendor-model --json
CodexModelSync remove --slug vendor-model --expected-source-digest <source_digest> --json
CodexModelSync reasoning --slug vendor-model --efforts low,high,max --default-effort high --expected-source-digest <source_digest> --json
CodexModelSync sync --json
```

`add` follows the same template rules as the GUI: `add --slug <id> --template <existing-id> --name <name> --description <text>`, with optional `--context-window`, `--image`, `--original-image-detail`, and reasoning effort flags. Run `preview add` first to inspect the candidate, then pass the read `source_digest` via `--expected-source-digest` to perform the write.

### `codex_models.cli.v1` JSON Protocol

Management commands emit `codex_models.cli.v1`, including the source path, SHA-256 `source_digest` of raw file bytes, custom models, and existing merged catalog `catalog_digest` / `catalog_models`. Writes require the current source digest; a digest mismatch returns `source_conflict` without creating backups or overwriting newer content. The CLI and GUI share the same editor, backup, and write-lock implementation. `preview` writes nothing; `source_saved` indicates only that the custom source was saved; `sync_required: true` indicates the sync service still needs to run to update the catalog used by Codex. `sync` continues returning the existing `updated` / `no_change` record.

Under `--json`, errors also emit a single JSON payload and exit non-zero. If an invocation is interrupted or its outcome is unknown, run `read` first to verify the current digest and objects before deciding next steps—never blindly repeat mutations. Agents can perform these steps in headless environments while the native app remains the primary tool for ongoing model management.

### Building from Source & Release Pipeline

Build, test, local development installation, and release/CI pipeline details (including `product-version.json`, Sparkle contract verification, and Homebrew cask distribution) are documented in [docs/development.md](./docs/development.md).

</details>

## License

This project is licensed under the [Apache License 2.0](./LICENSE).
