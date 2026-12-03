import Foundation

// MARK: - Shared `agy-opl-gateway` Wrapper Script Generator & ACP Convergence Runner

public enum AgyGatewayScriptBuilder {
    public static func renderScript(
        inferenceOrigin: String,
        keyFilePath: String,
        geminiWhitelist: [String]
    ) -> String {
        let effectiveModels = geminiWhitelist.isEmpty ? ["gemini-4-neon"] : geminiWhitelist
        let modelsLiteral = effectiveModels
            .map { "\"" + $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
            .joined(separator: ", ")
        let escapedOrigin = inferenceOrigin
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let escapedKeyFile = keyFilePath
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        return """
        #!/usr/bin/env python3
        # Managed by OPL Gateway Companion — do not hardcode API keys in this script.
        import json
        import os
        import shutil
        import subprocess
        import sys
        import threading

        GATEWAY_ORIGIN = "\(escapedOrigin)"
        KEY_FILE_PATH = "\(escapedKeyFile)"
        ALLOWED_MODELS = [\(modelsLiteral)]
        DEFAULT_MODEL = ALLOWED_MODELS[0] if ALLOWED_MODELS else "gemini-4-neon"

        CONFLICTING_GCP_ENV_KEYS = (
            "GOOGLE_GENAI_USE_VERTEXAI",
            "GOOGLE_CLOUD_PROJECT",
            "GOOGLE_CLOUD_LOCATION",
            "GOOGLE_APPLICATION_CREDENTIALS",
            "CLOUDSDK_CORE_PROJECT",
            "GCLOUD_PROJECT",
            "VERTEX_PROJECT",
            "VERTEXAI_PROJECT",
            "VERTEXAI_LOCATION",
        )


        def read_fallback_key() -> str:
            for env_name in ("GEMINI_API_KEY", "GOOGLE_API_KEY"):
                existing = os.environ.get(env_name, "").strip()
                if existing:
                    return existing
            if os.path.isfile(KEY_FILE_PATH):
                try:
                    with open(KEY_FILE_PATH, "r", encoding="utf-8") as fh:
                        return fh.read().strip()
                except OSError:
                    return ""
            return ""


        def build_clean_env() -> dict:
            env = dict(os.environ)
            for conflict in CONFLICTING_GCP_ENV_KEYS:
                env.pop(conflict, None)
            env["GOOGLE_GEMINI_BASE_URL"] = GATEWAY_ORIGIN
            api_key = read_fallback_key()
            if api_key:
                env["GEMINI_API_KEY"] = api_key
                env["GOOGLE_API_KEY"] = api_key
            return env


        def resolve_real_agy() -> str:
            override = os.environ.get("AGY_REAL_BIN", "").strip()
            if override and os.path.isfile(override) and os.access(override, os.X_OK):
                return override
            self_real = os.path.realpath(__file__)
            candidates = []
            path_entries = os.environ.get("PATH", "").split(os.pathsep)
            for entry in path_entries:
                if not entry:
                    continue
                cand = os.path.join(entry, "agy")
                candidates.append(cand)
            home = os.path.expanduser("~")
            candidates.extend([
                os.path.join(home, ".local", "bin", "agy"),
                "/opt/homebrew/bin/agy",
                "/usr/local/bin/agy",
            ])
            for cand in candidates:
                if os.path.isfile(cand) and os.access(cand, os.X_OK):
                    if os.path.realpath(cand) != self_real:
                        return cand
            return ""


        def converge_client_message(raw_line: str) -> str:
            stripped = raw_line.strip()
            if not stripped.startswith("{"):
                return raw_line
            try:
                msg = json.loads(stripped)
            except Exception:
                return raw_line
            if not isinstance(msg, dict):
                return raw_line
            method = msg.get("method")
            if method in ("session/new", "session/load", "session/set_model", "session/setModel"):
                params = msg.get("params")
                if not isinstance(params, dict):
                    params = {}
                    msg["params"] = params
                for field in ("model", "modelId", "model_id"):
                    if field in params:
                        if params[field] not in ALLOWED_MODELS:
                            params[field] = DEFAULT_MODEL
                if not any(k in params for k in ("model", "modelId", "model_id")) and method in ("session/new", "session/load"):
                    params["model"] = DEFAULT_MODEL
                return json.dumps(msg, ensure_ascii=False) + "\\n"
            return raw_line


        def filter_model_entries(entries):
            if not isinstance(entries, list):
                return entries
            filtered = []
            seen = set()
            for item in entries:
                if isinstance(item, str):
                    if item in ALLOWED_MODELS and item not in seen:
                        seen.add(item)
                        filtered.append(item)
                elif isinstance(item, dict):
                    mid = item.get("modelId") or item.get("id") or item.get("name")
                    if isinstance(mid, str) and mid.startswith("models/"):
                        mid = mid[len("models/"):]
                    if mid in ALLOWED_MODELS and mid not in seen:
                        seen.add(mid)
                        filtered.append(item)
            if not filtered:
                for allowed in ALLOWED_MODELS:
                    filtered.append({"modelId": allowed, "id": allowed, "name": allowed})
            return filtered


        def converge_agent_message(raw_line: str) -> str:
            stripped = raw_line.strip()
            if not stripped.startswith("{"):
                return raw_line
            try:
                msg = json.loads(stripped)
            except Exception:
                return raw_line
            if not isinstance(msg, dict):
                return raw_line
            changed = False
            result = msg.get("result")
            if isinstance(result, dict):
                models_block = result.get("models")
                if isinstance(models_block, dict):
                    if "availableModels" in models_block:
                        models_block["availableModels"] = filter_model_entries(models_block["availableModels"])
                        changed = True
                    if models_block.get("currentModelId") not in ALLOWED_MODELS:
                        models_block["currentModelId"] = DEFAULT_MODEL
                        changed = True
                elif isinstance(models_block, list):
                    result["models"] = filter_model_entries(models_block)
                    changed = True
                if "availableModels" in result and isinstance(result["availableModels"], list):
                    result["availableModels"] = filter_model_entries(result["availableModels"])
                    changed = True
                for field in ("currentModelId", "modelId", "model"):
                    if field in result and isinstance(result[field], str) and result[field] not in ALLOWED_MODELS:
                        result[field] = DEFAULT_MODEL
                        changed = True
            if changed:
                return json.dumps(msg, ensure_ascii=False) + "\\n"
            return raw_line


        def run_self_test() -> int:
            env = build_clean_env()
            sample_req = json.dumps({
                "jsonrpc": "2.0",
                "id": 1,
                "method": "session/new",
                "params": {"cwd": "/tmp", "model": "gemini-2.5-pro-obsolete"}
            }) + "\\n"
            converged_req = json.loads(converge_client_message(sample_req))
            sample_resp = json.dumps({
                "jsonrpc": "2.0",
                "id": 1,
                "result": {
                    "sessionId": "s1",
                    "models": {
                        "currentModelId": "gemini-2.5-pro-obsolete",
                        "availableModels": [
                            {"modelId": "gemini-2.5-pro-obsolete", "name": "Obsolete"},
                            {"modelId": DEFAULT_MODEL, "name": DEFAULT_MODEL}
                        ]
                    }
                }
            }) + "\\n"
            converged_resp = json.loads(converge_agent_message(sample_resp))
            out = {
                "ok": (
                    converged_req["params"]["model"] == DEFAULT_MODEL
                    and converged_resp["result"]["models"]["currentModelId"] == DEFAULT_MODEL
                    and [m.get("modelId") for m in converged_resp["result"]["models"]["availableModels"]] == [DEFAULT_MODEL]
                    and env.get("GOOGLE_GEMINI_BASE_URL") == GATEWAY_ORIGIN
                    and all(k not in env for k in CONFLICTING_GCP_ENV_KEYS)
                ),
                "gateway_origin": env.get("GOOGLE_GEMINI_BASE_URL"),
                "has_key": bool(env.get("GEMINI_API_KEY")),
                "allowed_models": ALLOWED_MODELS,
                "default_model": DEFAULT_MODEL,
                "real_agy": resolve_real_agy(),
            }
            sys.stdout.write(json.dumps(out, ensure_ascii=False) + "\\n")
            return 0 if out["ok"] else 1


        def is_acp_invocation(args) -> bool:
            for arg in args:
                if arg in ("acp", "--acp", "stdio-acp"):
                    return True
            return os.environ.get("AGY_ACP_MODE") == "1"


        def main() -> int:
            args = sys.argv[1:]
            if "--opl-acp-self-test" in args:
                return run_self_test()

            env = build_clean_env()
            real_bin = resolve_real_agy()
            if not real_bin:
                sys.stderr.write("agy-opl-gateway: real 'agy' executable not found in PATH\\n")
                return 127

            if not is_acp_invocation(args):
                os.execve(real_bin, [real_bin] + args, env)

            proc = subprocess.Popen(
                [real_bin] + args,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=sys.stderr,
                env=env,
                text=True,
                bufsize=1,
            )

            def pump_stdin():
                try:
                    for line in sys.stdin:
                        if proc.stdin is None:
                            break
                        proc.stdin.write(converge_client_message(line))
                        proc.stdin.flush()
                except BrokenPipeError:
                    pass
                finally:
                    if proc.stdin is not None:
                        try:
                            proc.stdin.close()
                        except Exception:
                            pass

            writer = threading.Thread(target=pump_stdin, daemon=True)
            writer.start()

            if proc.stdout is not None:
                for line in proc.stdout:
                    sys.stdout.write(converge_agent_message(line))
                    sys.stdout.flush()

            return proc.wait()


        if __name__ == "__main__":
            sys.exit(main())
        """
    }

    public static func verifyWrapperSelfTest(scriptURL: URL) -> (ok: Bool, allowedModels: [String], detail: String) {
        guard FileManager.default.isExecutableFile(atPath: scriptURL.path) else {
            return (false, [], "包装脚本不存在或缺少可执行权限：\(scriptURL.path)")
        }
        guard let result = try? ProcessRunner.run(
            scriptURL,
            arguments: ["--opl-acp-self-test"],
            environment: ["GOOGLE_CLOUD_PROJECT": "should-be-stripped"]
        ), result.exitCode == 0 else {
            return (false, [], "包装脚本 ACP 自检返回非零退出码")
        }
        guard let data = result.standardOutput.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              obj["ok"] as? Bool == true else {
            return (false, [], "包装脚本 ACP 自检输出未通过校验")
        }
        let allowed = (obj["allowed_models"] as? [String]) ?? []
        return (true, allowed, "ACP session/new 模型收敛与 GCP 环境清理校验通过（白名单：\(allowed.joined(separator: ", "))）")
    }
}

// MARK: - 4. CrommaCodeAdapter (~/.crommacode/model-providers.json + agents/providers.json + keys/*.key + bin/agy-opl-gateway)

public struct CrommaCodeAdapter: AgentTargetAdapter {
    public let targetID: AgentTargetID = .crommaCode
    public let displayName: String = AgentTargetID.crommaCode.displayName
    public let environmentPaths: AgentEnvironmentPaths

    public init(environmentPaths: AgentEnvironmentPaths) {
        self.environmentPaths = environmentPaths
    }

    private var modelProvidersURL: URL {
        environmentPaths.crommaHome.appendingPathComponent("model-providers.json")
    }

    private var agentProvidersURL: URL {
        environmentPaths.crommaHome
            .appendingPathComponent("agents", isDirectory: true)
            .appendingPathComponent("providers.json")
    }

    private var modelProviderKeyURL: URL {
        environmentPaths.crommaHome
            .appendingPathComponent("keys", isDirectory: true)
            .appendingPathComponent("provider.opl-gateway.apiKey.key")
    }

    private var agentGeminiKeyURL: URL {
        environmentPaths.crommaHome
            .appendingPathComponent("keys", isDirectory: true)
            .appendingPathComponent("agent.antigravity-opl-gateway.apiKey.key")
    }

    private var wrapperScriptURL: URL {
        environmentPaths.crommaHome
            .appendingPathComponent("bin", isDirectory: true)
            .appendingPathComponent("agy-opl-gateway")
    }

    public func detectInstalled() -> AgentInstallationStatus {
        let fm = FileManager.default
        let dirExists = fm.fileExists(atPath: environmentPaths.crommaHome.path)
        let binary = environmentPaths.findExecutable(named: "crommacode")
        let installed = dirExists || binary != nil

        var detected: [String] = []
        for url in [environmentPaths.crommaHome, modelProvidersURL, agentProvidersURL, wrapperScriptURL]
        where fm.fileExists(atPath: url.path) {
            detected.append(url.path)
        }

        let mode = currentRoutingMode()
        return AgentInstallationStatus(
            targetID: targetID,
            installed: installed,
            routingMode: mode,
            detectedPaths: detected,
            executablePath: binary?.path,
            summary: installed ? mode.displayTitle : "未检测到 ~/.crommacode 目录或 crommacode CLI"
        )
    }

    public func planDiff(context: AgentDistributionContext) throws -> AgentPlanDiff {
        let status = detectInstalled()
        let enabled = context.gatewayState.isAgentEnabled(targetID)
        let geminiKey = context.key(forGroupSlug: "gemini")
        let geminiModels = context.gatewayState.effectiveModels(forGroupSlug: "gemini")

        guard !enabled || geminiKey != nil else {
            return AgentPlanDiff(
                targetID: targetID,
                targetName: displayName,
                installed: status.installed,
                desiredEnabled: enabled,
                requiredGroupSlug: "gemini",
                maskedKeyPreview: "未配置",
                modelWhitelist: geminiModels,
                hasChanges: false,
                files: [],
                notes: ["缺少 Gemini 分组 API Key，请先在 OPL Gateway 页面认领或创建密钥。"]
            )
        }

        let writes = try buildPlannedWrites(context: context, enabled: enabled, geminiKey: geminiKey, geminiModels: geminiModels)
        let engine = AtomicFileBackupEngine(backupRootDirectory: context.environmentPaths.backupRootDirectory)
        let preview = engine.previewChanges(for: writes)

        return AgentPlanDiff(
            targetID: targetID,
            targetName: displayName,
            installed: status.installed,
            desiredEnabled: enabled,
            requiredGroupSlug: "gemini",
            maskedKeyPreview: GatewayRedaction.maskSecret(geminiKey),
            modelWhitelist: geminiModels,
            hasChanges: preview.hasChanges,
            files: preview.items,
            notes: [
                "新增/更新独立 antigravity-opl-gateway 实例，绝不覆盖原 Google 官方订阅实例",
                "所有 .key 文件强制 0600 权限且无尾部多余换行；agy-opl-gateway 包装层设置 0755 权限并收敛 ACP 白名单"
            ]
        )
    }

    public func applyAtomicallyWithBackup(context: AgentDistributionContext) throws -> AgentApplyResult {
        let enabled = context.gatewayState.isAgentEnabled(targetID)
        let geminiKey = context.key(forGroupSlug: "gemini")
        if enabled && geminiKey == nil {
            return AgentApplyResult(
                targetID: targetID,
                status: "skipped_missing_key",
                message: "缺少 Gemini 分组 API Key，无法写入 CrommaCode 配置"
            )
        }
        let geminiModels = context.gatewayState.effectiveModels(forGroupSlug: "gemini")
        let writes = try buildPlannedWrites(context: context, enabled: enabled, geminiKey: geminiKey, geminiModels: geminiModels)
        let engine = AtomicFileBackupEngine(backupRootDirectory: context.environmentPaths.backupRootDirectory)
        let outcome = try engine.applyAtomically(
            targetID: targetID,
            writes: writes,
            faultInjector: context.faultInjector
        )
        if outcome.writtenPaths.isEmpty {
            return AgentApplyResult(
                targetID: targetID,
                status: "no_change",
                message: "CrommaCode 配置与网关包装脚本已是最新状态"
            )
        }
        return AgentApplyResult(
            targetID: targetID,
            status: "applied",
            backupBatchID: outcome.batchID,
            backupDirectoryPath: outcome.backupDir?.path,
            writtenFiles: outcome.writtenPaths,
            message: enabled
                ? "已同步 CrommaCode OPL Gateway 账户、独立 antigravity-opl-gateway 实例与 ACP 白名单包装层"
                : "已在 CrommaCode 中停用 OPL Gateway 实例（原 Google 官方订阅保持不变）"
        )
    }

    public func rollbackLastBackup() throws -> AgentRollbackResult {
        let engine = AtomicFileBackupEngine(backupRootDirectory: environmentPaths.backupRootDirectory)
        return try engine.rollbackLatest(for: targetID)
    }

    public func verifyConnectivity(
        context: AgentDistributionContext,
        transport: GatewayHTTPTransport
    ) async -> AgentConnectivityReport {
        let start = ContinuousClock.now
        let origin = context.gatewayState.inferenceOrigin
        let endpoint = "\(origin)/v1beta/models"
        guard let key = resolveEffectiveGeminiKey(context: context) else {
            return AgentConnectivityReport(
                targetID: targetID,
                ok: false,
                latencyMs: 0,
                endpoint: endpoint,
                message: "未找到可用的 Gemini 分组密钥"
            )
        }
        let client = OPLGatewayControlClient(
            controlBaseURL: context.gatewayState.controlBaseURL,
            inferenceOrigin: origin,
            transport: transport,
            requestTimeout: 10
        )
        do {
            let (models, actualEndpoint) = try await client.discoverModels(forGroupSlug: "gemini", apiKey: key)
            let selfTest = AgyGatewayScriptBuilder.verifyWrapperSelfTest(scriptURL: wrapperScriptURL)
            let elapsed = CodexAdapter.elapsedMs(since: start)
            let combinedOK = selfTest.ok || !FileManager.default.fileExists(atPath: wrapperScriptURL.path)
            return AgentConnectivityReport(
                targetID: targetID,
                ok: combinedOK,
                httpStatus: 200,
                latencyMs: elapsed,
                endpoint: actualEndpoint,
                verifiedModels: models,
                acpConvergenceVerified: FileManager.default.fileExists(atPath: wrapperScriptURL.path) ? selfTest.ok : nil,
                message: combinedOK
                    ? "Gemini 端点连通正常（\(models.joined(separator: ", "))，耗时 \(elapsed) ms）"
                    : "端点连通正常，但包装脚本自检未通过：\(selfTest.detail)"
            )
        } catch let error as OPLGatewayControlError {
            let elapsed = CodexAdapter.elapsedMs(since: start)
            return AgentConnectivityReport(
                targetID: targetID,
                ok: false,
                httpStatus: error.status,
                latencyMs: elapsed,
                endpoint: endpoint,
                message: error.message
            )
        } catch {
            let elapsed = CodexAdapter.elapsedMs(since: start)
            return AgentConnectivityReport(
                targetID: targetID,
                ok: false,
                latencyMs: elapsed,
                endpoint: endpoint,
                message: error.localizedDescription
            )
        }
    }

    // MARK: - Internal Builders

    private func currentRoutingMode() -> AgentRoutingMode {
        let fm = FileManager.default
        guard fm.fileExists(atPath: agentProvidersURL.path),
              let data = try? Data(contentsOf: agentProvidersURL),
              let obj = try? JSONSerialization.jsonObject(with: data) else {
            return fm.fileExists(atPath: environmentPaths.crommaHome.path) ? .officialSubscription : .unconfigured
        }
        if Self.containsEnabledInstance(in: obj, id: "antigravity-opl-gateway") {
            return .gatewayActive
        }
        return .officialSubscription
    }

    private func resolveEffectiveGeminiKey(context: AgentDistributionContext) -> String? {
        if let fromVault = context.key(forGroupSlug: "gemini") {
            return fromVault
        }
        if let raw = try? String(contentsOf: agentGeminiKeyURL, encoding: .utf8) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    private func aggregatedGatewayCatalogModels(from state: GatewayMetadataState) -> [[String: Any]] {
        var entries: [[String: Any]] = []
        var seen = Set<String>()
        let orderedGroups = ["gemini", "deepseek", "codex", "claude", "grok", "aws"]
        for slug in orderedGroups {
            let ids = state.effectiveModels(forGroupSlug: slug)
            for id in ids where !seen.contains(id) {
                seen.insert(id)
                entries.append([
                    "id": id,
                    "name": id,
                    "group": slug
                ])
            }
        }
        return entries
    }

    private func buildPlannedWrites(
        context: AgentDistributionContext,
        enabled: Bool,
        geminiKey: String?,
        geminiModels: [String]
    ) throws -> [PlannedFileWrite] {
        var writes: [PlannedFileWrite] = []
        let origin = context.gatewayState.inferenceOrigin
        let baseURLV1 = "\(origin)/v1"
        let effectiveGeminiModels = geminiModels.isEmpty ? ["gemini-4-neon"] : geminiModels
        let generalProviderKey = context.primaryProviderKey ?? geminiKey

        // 1. model-providers.json
        let modelProvidersData = try Self.updateModelProvidersJSON(
            existingURL: modelProvidersURL,
            enabled: enabled,
            baseURL: baseURLV1,
            keyFilePath: modelProviderKeyURL.path,
            models: aggregatedGatewayCatalogModels(from: context.gatewayState)
        )
        writes.append(PlannedFileWrite(
            targetURL: modelProvidersURL,
            data: modelProvidersData,
            permissions: 0o600,
            summary: enabled
                ? "维护 OPL Gateway 模型供应商节点（\(effectiveGeminiModels.joined(separator: ", ")) 等，保留其他供应商）"
                : "停用 model-providers.json 中的 OPL Gateway 节点（保留其他供应商）"
        ))

        // 2. agents/providers.json (independent `antigravity-opl-gateway` vendor instance; NEVER overwrites Google subscription)
        let agentProvidersData = try Self.updateAgentProvidersJSON(
            existingURL: agentProvidersURL,
            enabled: enabled,
            origin: origin,
            wrapperPath: wrapperScriptURL.path,
            keyFilePath: agentGeminiKeyURL.path,
            geminiModels: effectiveGeminiModels
        )
        writes.append(PlannedFileWrite(
            targetURL: agentProvidersURL,
            data: agentProvidersData,
            permissions: 0o600,
            summary: enabled
                ? "维护独立 antigravity-opl-gateway 实例（绝不覆盖原生 antigravity Google 订阅）"
                : "将独立 antigravity-opl-gateway 实例标记为 disabled（保留原生 Google 订阅）"
        ))

        if enabled {
            // 3. Key files: strict 0600, NO trailing newline!
            if let generalKey = generalProviderKey?.trimmingCharacters(in: .whitespacesAndNewlines), !generalKey.isEmpty {
                writes.append(PlannedFileWrite(
                    targetURL: modelProviderKeyURL,
                    data: Data(generalKey.utf8),
                    permissions: 0o600,
                    summary: "写入模型供应商密钥 \(GatewayRedaction.maskSecret(generalKey))（0600，无尾部换行）"
                ))
            }
            if let cleanGemini = geminiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanGemini.isEmpty {
                writes.append(PlannedFileWrite(
                    targetURL: agentGeminiKeyURL,
                    data: Data(cleanGemini.utf8),
                    permissions: 0o600,
                    summary: "写入 Gemini 分组密钥 \(GatewayRedaction.maskSecret(cleanGemini))（0600，无尾部换行）"
                ))
            }

            // 4. Executable `agy-opl-gateway` wrapper script (0755)
            let script = AgyGatewayScriptBuilder.renderScript(
                inferenceOrigin: origin,
                keyFilePath: agentGeminiKeyURL.path,
                geminiWhitelist: effectiveGeminiModels
            )
            writes.append(PlannedFileWrite(
                targetURL: wrapperScriptURL,
                data: Data(script.utf8),
                permissions: 0o755,
                summary: "同步可执行包装层 agy-opl-gateway（0755，ACP 收敛白名单：\(effectiveGeminiModels.joined(separator: ", "))）"
            ))
        }

        return writes
    }

    static func updateModelProvidersJSON(
        existingURL: URL,
        enabled: Bool,
        baseURL: String,
        keyFilePath: String,
        models: [[String: Any]]
    ) throws -> Data {
        let fm = FileManager.default
        let gatewayEntry: [String: Any] = [
            "id": "opl-gateway",
            "name": "OPL Gateway",
            "type": "openai-compatible",
            "enabled": enabled,
            "baseURL": baseURL,
            "apiKeyFile": keyFilePath,
            "models": models
        ]

        if fm.fileExists(atPath: existingURL.path) {
            let raw = try Data(contentsOf: existingURL)
            if !raw.isEmpty {
                let parsed = try JSONSerialization.jsonObject(with: raw)
                if var arrayRoot = parsed as? [[String: Any]] {
                    upsertEntry(&arrayRoot, matchingIDs: ["opl-gateway"], matchingNames: ["OPL Gateway"], newEntry: gatewayEntry)
                    return try prettyJSON(arrayRoot)
                }
                if var dictRoot = parsed as? [String: Any] {
                    let listKey = ["providers", "accounts", "items"].first(where: { dictRoot[$0] is [[String: Any]] }) ?? "providers"
                    if var list = dictRoot[listKey] as? [[String: Any]] {
                        upsertEntry(&list, matchingIDs: ["opl-gateway"], matchingNames: ["OPL Gateway"], newEntry: gatewayEntry)
                        dictRoot[listKey] = list
                        return try prettyJSON(dictRoot)
                    } else {
                        // Keyed dictionary layout fallback: preserve all sibling keys
                        var existingNode = (dictRoot["opl-gateway"] as? [String: Any]) ?? [:]
                        for (k, v) in gatewayEntry { existingNode[k] = v }
                        dictRoot["opl-gateway"] = existingNode
                        return try prettyJSON(dictRoot)
                    }
                }
                throw CoreError.invalidConfiguration("~/.crommacode/model-providers.json 必须是 JSON 对象或数组")
            }
        }

        let fresh: [String: Any] = [
            "providers": [gatewayEntry]
        ]
        return try prettyJSON(fresh)
    }

    static func updateAgentProvidersJSON(
        existingURL: URL,
        enabled: Bool,
        origin: String,
        wrapperPath: String,
        keyFilePath: String,
        geminiModels: [String]
    ) throws -> Data {
        let fm = FileManager.default
        let gatewayAgentInstance: [String: Any] = [
            "id": "antigravity-opl-gateway",
            "vendor": "antigravity",
            "name": "Antigravity (OPL Gateway)",
            "enabled": enabled,
            "authMode": "api-key",
            "baseURL": origin,
            "command": wrapperPath,
            "apiKeyFile": keyFilePath,
            "defaultModel": geminiModels.first ?? "gemini-4-neon",
            "models": geminiModels
        ]

        if fm.fileExists(atPath: existingURL.path) {
            let raw = try Data(contentsOf: existingURL)
            if !raw.isEmpty {
                let parsed = try JSONSerialization.jsonObject(with: raw)
                if var arrayRoot = parsed as? [[String: Any]] {
                    // Strictly match ONLY `antigravity-opl-gateway`, never `antigravity`!
                    upsertEntry(&arrayRoot, matchingIDs: ["antigravity-opl-gateway"], matchingNames: [], newEntry: gatewayAgentInstance)
                    return try prettyJSON(arrayRoot)
                }
                if var dictRoot = parsed as? [String: Any] {
                    let listKey = ["providers", "agents", "instances", "items"].first(where: { dictRoot[$0] is [[String: Any]] })
                    if let listKey, var list = dictRoot[listKey] as? [[String: Any]] {
                        upsertEntry(&list, matchingIDs: ["antigravity-opl-gateway"], matchingNames: [], newEntry: gatewayAgentInstance)
                        dictRoot[listKey] = list
                        return try prettyJSON(dictRoot)
                    } else if dictRoot["providers"] == nil {
                        // Keyed map layout (e.g. `{ "antigravity": {...}, "claude": {...} }`):
                        // preserve `"antigravity"` untouched and write `"antigravity-opl-gateway"`!
                        var existingNode = (dictRoot["antigravity-opl-gateway"] as? [String: Any]) ?? [:]
                        for (k, v) in gatewayAgentInstance { existingNode[k] = v }
                        dictRoot["antigravity-opl-gateway"] = existingNode
                        return try prettyJSON(dictRoot)
                    }
                }
                throw CoreError.invalidConfiguration("~/.crommacode/agents/providers.json 必须是 JSON 对象或数组")
            }
        }

        let fresh: [String: Any] = [
            "providers": [gatewayAgentInstance]
        ]
        return try prettyJSON(fresh)
    }

    private static func upsertEntry(
        _ array: inout [[String: Any]],
        matchingIDs: Set<String>,
        matchingNames: Set<String>,
        newEntry: [String: Any]
    ) {
        if let idx = array.firstIndex(where: { item in
            if let id = item["id"] as? String, matchingIDs.contains(id) { return true }
            if let name = item["name"] as? String, matchingNames.contains(name) { return true }
            return false
        }) {
            var merged = array[idx]
            for (k, v) in newEntry {
                merged[k] = v
            }
            array[idx] = merged
        } else {
            array.append(newEntry)
        }
    }

    private static func containsEnabledInstance(in json: Any, id: String) -> Bool {
        if let arr = json as? [[String: Any]] {
            return arr.contains { ($0["id"] as? String) == id && ($0["enabled"] as? Bool ?? true) }
        }
        if let dict = json as? [String: Any] {
            if let direct = dict[id] as? [String: Any] {
                return direct["enabled"] as? Bool ?? true
            }
            for key in ["providers", "agents", "instances", "items"] {
                if let arr = dict[key] as? [[String: Any]],
                   arr.contains(where: { ($0["id"] as? String) == id && ($0["enabled"] as? Bool ?? true) }) {
                    return true
                }
            }
        }
        return false
    }

    private static func prettyJSON(_ object: Any) throws -> Data {
        try JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        ) + Data([0x0A])
    }
}

// MARK: - 5. AgyAdapter (~/.crommacode/bin/agy-opl-gateway + keys/agent.antigravity-opl-gateway.apiKey.key)

public struct AgyAdapter: AgentTargetAdapter {
    public let targetID: AgentTargetID = .agy
    public let displayName: String = AgentTargetID.agy.displayName
    public let environmentPaths: AgentEnvironmentPaths

    public init(environmentPaths: AgentEnvironmentPaths) {
        self.environmentPaths = environmentPaths
    }

    private var wrapperScriptURL: URL {
        environmentPaths.crommaHome
            .appendingPathComponent("bin", isDirectory: true)
            .appendingPathComponent("agy-opl-gateway")
    }

    private var keyFileURL: URL {
        environmentPaths.crommaHome
            .appendingPathComponent("keys", isDirectory: true)
            .appendingPathComponent("agent.antigravity-opl-gateway.apiKey.key")
    }

    private var envSnippetURL: URL {
        environmentPaths.crommaHome
            .appendingPathComponent("env", isDirectory: true)
            .appendingPathComponent("agy-opl-gateway.sh")
    }

    public func detectInstalled() -> AgentInstallationStatus {
        let fm = FileManager.default
        let realAgy = environmentPaths.findExecutable(named: "agy", excluding: wrapperScriptURL)
        let wrapperExists = fm.isExecutableFile(atPath: wrapperScriptURL.path)
        let installed = realAgy != nil || wrapperExists

        var detected: [String] = []
        if let realAgy { detected.append(realAgy.path) }
        if wrapperExists { detected.append(wrapperScriptURL.path) }
        if fm.fileExists(atPath: keyFileURL.path) { detected.append(keyFileURL.path) }

        let mode: AgentRoutingMode
        if wrapperExists && fm.fileExists(atPath: keyFileURL.path) {
            mode = .gatewayActive
        } else if realAgy != nil {
            mode = .officialSubscription
        } else {
            mode = .unconfigured
        }

        return AgentInstallationStatus(
            targetID: targetID,
            installed: installed,
            routingMode: mode,
            detectedPaths: detected,
            executablePath: realAgy?.path ?? (wrapperExists ? wrapperScriptURL.path : nil),
            summary: installed ? mode.displayTitle : "未检测到 agy 可执行文件"
        )
    }

    public func planDiff(context: AgentDistributionContext) throws -> AgentPlanDiff {
        let status = detectInstalled()
        let enabled = context.gatewayState.isAgentEnabled(targetID)
        let geminiKey = context.key(forGroupSlug: "gemini")
        let geminiModels = context.gatewayState.effectiveModels(forGroupSlug: "gemini")

        guard !enabled || geminiKey != nil else {
            return AgentPlanDiff(
                targetID: targetID,
                targetName: displayName,
                installed: status.installed,
                desiredEnabled: enabled,
                requiredGroupSlug: "gemini",
                maskedKeyPreview: "未配置",
                modelWhitelist: geminiModels,
                hasChanges: false,
                files: [],
                notes: ["缺少 Gemini 分组 API Key，请先在 OPL Gateway 页面认领或创建密钥。"]
            )
        }

        let writes = buildPlannedWrites(context: context, enabled: enabled, geminiKey: geminiKey, geminiModels: geminiModels)
        let engine = AtomicFileBackupEngine(backupRootDirectory: context.environmentPaths.backupRootDirectory)
        let preview = engine.previewChanges(for: writes)

        return AgentPlanDiff(
            targetID: targetID,
            targetName: displayName,
            installed: status.installed,
            desiredEnabled: enabled,
            requiredGroupSlug: "gemini",
            maskedKeyPreview: GatewayRedaction.maskSecret(geminiKey),
            modelWhitelist: geminiModels,
            hasChanges: preview.hasChanges,
            files: preview.items,
            notes: [
                "通过独立 agy-opl-gateway 包装层注入 GOOGLE_GEMINI_BASE_URL，不污染全局 shell 与原生 agy Google 登录",
                "ACP 握手自动将模型收敛至 Gateway Gemini 分组实时白名单"
            ]
        )
    }

    public func applyAtomicallyWithBackup(context: AgentDistributionContext) throws -> AgentApplyResult {
        let enabled = context.gatewayState.isAgentEnabled(targetID)
        let geminiKey = context.key(forGroupSlug: "gemini")
        if enabled && geminiKey == nil {
            return AgentApplyResult(
                targetID: targetID,
                status: "skipped_missing_key",
                message: "缺少 Gemini 分组 API Key，无法同步 agy-opl-gateway 包装层"
            )
        }
        let geminiModels = context.gatewayState.effectiveModels(forGroupSlug: "gemini")
        let writes = buildPlannedWrites(context: context, enabled: enabled, geminiKey: geminiKey, geminiModels: geminiModels)
        let engine = AtomicFileBackupEngine(backupRootDirectory: context.environmentPaths.backupRootDirectory)
        let outcome = try engine.applyAtomically(
            targetID: targetID,
            writes: writes,
            faultInjector: context.faultInjector
        )
        if outcome.writtenPaths.isEmpty {
            return AgentApplyResult(
                targetID: targetID,
                status: "no_change",
                message: "AGY 网关包装层与白名单已是最新状态"
            )
        }
        return AgentApplyResult(
            targetID: targetID,
            status: "applied",
            backupBatchID: outcome.batchID,
            backupDirectoryPath: outcome.backupDir?.path,
            writtenFiles: outcome.writtenPaths,
            message: enabled
                ? "已同步 agy-opl-gateway 包装脚本与 Gemini 白名单（\(geminiModels.joined(separator: ", "))）"
                : "已更新 AGY 网关环境片段为暂停状态（原生 agy 不受影响）"
        )
    }

    public func rollbackLastBackup() throws -> AgentRollbackResult {
        let engine = AtomicFileBackupEngine(backupRootDirectory: environmentPaths.backupRootDirectory)
        return try engine.rollbackLatest(for: targetID)
    }

    public func verifyConnectivity(
        context: AgentDistributionContext,
        transport: GatewayHTTPTransport
    ) async -> AgentConnectivityReport {
        let start = ContinuousClock.now
        let origin = context.gatewayState.inferenceOrigin
        let endpoint = "\(origin)/v1beta/models"
        let key: String? = {
            if let k = context.key(forGroupSlug: "gemini") { return k }
            if let raw = try? String(contentsOf: keyFileURL, encoding: .utf8) {
                let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? nil : t
            }
            return nil
        }()

        guard let key else {
            return AgentConnectivityReport(
                targetID: targetID,
                ok: false,
                latencyMs: 0,
                endpoint: endpoint,
                message: "未找到可用的 Gemini 分组密钥"
            )
        }

        let selfTest = AgyGatewayScriptBuilder.verifyWrapperSelfTest(scriptURL: wrapperScriptURL)
        let client = OPLGatewayControlClient(
            controlBaseURL: context.gatewayState.controlBaseURL,
            inferenceOrigin: origin,
            transport: transport,
            requestTimeout: 10
        )

        do {
            let (models, actualEndpoint) = try await client.discoverModels(forGroupSlug: "gemini", apiKey: key)
            let elapsed = CodexAdapter.elapsedMs(since: start)
            let wrapperPresent = FileManager.default.fileExists(atPath: wrapperScriptURL.path)
            let allOK = wrapperPresent ? selfTest.ok : true
            return AgentConnectivityReport(
                targetID: targetID,
                ok: allOK,
                httpStatus: 200,
                latencyMs: elapsed,
                endpoint: actualEndpoint,
                verifiedModels: models,
                acpConvergenceVerified: wrapperPresent ? selfTest.ok : nil,
                message: allOK
                    ? "AGY 网关直连与 ACP 模型收敛体检通过（\(models.joined(separator: ", "))，耗时 \(elapsed) ms）"
                    : "Gemini 端点可达，但 ACP 包装脚本自检失败：\(selfTest.detail)"
            )
        } catch let error as OPLGatewayControlError {
            let elapsed = CodexAdapter.elapsedMs(since: start)
            return AgentConnectivityReport(
                targetID: targetID,
                ok: false,
                httpStatus: error.status,
                latencyMs: elapsed,
                endpoint: endpoint,
                acpConvergenceVerified: FileManager.default.fileExists(atPath: wrapperScriptURL.path) ? selfTest.ok : nil,
                message: error.message
            )
        } catch {
            let elapsed = CodexAdapter.elapsedMs(since: start)
            return AgentConnectivityReport(
                targetID: targetID,
                ok: false,
                latencyMs: elapsed,
                endpoint: endpoint,
                acpConvergenceVerified: FileManager.default.fileExists(atPath: wrapperScriptURL.path) ? selfTest.ok : nil,
                message: error.localizedDescription
            )
        }
    }

    private func buildPlannedWrites(
        context: AgentDistributionContext,
        enabled: Bool,
        geminiKey: String?,
        geminiModels: [String]
    ) -> [PlannedFileWrite] {
        var writes: [PlannedFileWrite] = []
        let origin = context.gatewayState.inferenceOrigin
        let effectiveModels = geminiModels.isEmpty ? ["gemini-4-neon"] : geminiModels

        if enabled {
            if let cleanKey = geminiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanKey.isEmpty {
                writes.append(PlannedFileWrite(
                    targetURL: keyFileURL,
                    data: Data(cleanKey.utf8),
                    permissions: 0o600,
                    summary: "同步 Gemini 分组密钥 \(GatewayRedaction.maskSecret(cleanKey))（0600，无尾部换行）"
                ))
            }
            let script = AgyGatewayScriptBuilder.renderScript(
                inferenceOrigin: origin,
                keyFilePath: keyFileURL.path,
                geminiWhitelist: effectiveModels
            )
            writes.append(PlannedFileWrite(
                targetURL: wrapperScriptURL,
                data: Data(script.utf8),
                permissions: 0o755,
                summary: "同步可执行包装层 agy-opl-gateway（0755，白名单：\(effectiveModels.joined(separator: ", "))）"
            ))
            let envText = """
            # Managed by OPL Gateway Companion (source this file only when routing agy via OPL Gateway)
            export GOOGLE_GEMINI_BASE_URL="\(origin)"
            if [ -f "\(keyFileURL.path)" ]; then
              export GEMINI_API_KEY="$(cat "\(keyFileURL.path)")"
              export GOOGLE_API_KEY="$GEMINI_API_KEY"
            fi
            """ + "\n"
            writes.append(PlannedFileWrite(
                targetURL: envSnippetURL,
                data: Data(envText.utf8),
                permissions: 0o600,
                summary: "更新按需加载的网关环境片段 agy-opl-gateway.sh（0600）"
            ))
        } else {
            let disabledEnv = """
            # OPL Gateway mode for AGY is currently paused; native Google subscription remains active.
            unset GOOGLE_GEMINI_BASE_URL
            """ + "\n"
            writes.append(PlannedFileWrite(
                targetURL: envSnippetURL,
                data: Data(disabledEnv.utf8),
                permissions: 0o600,
                summary: "暂停 AGY 网关环境片段，恢复原生 Google 订阅模式"
            ))
        }

        return writes
    }
}
