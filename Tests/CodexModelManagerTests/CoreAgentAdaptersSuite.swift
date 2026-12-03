@testable import CodexModelCore
import Foundation
import Testing
import TOMLKit

@Suite("Codex, Claude Code & DeepSeek Harness Adapters")
struct CoreAgentAdaptersSuite {
    @Test("CodexAdapter preserves TOML layout, user custom models, 0600 mode, and rollback")
    func verifyCodexAdapter() throws {
        let fx = try IsolatedAdapterSandbox()
        defer { fx.cleanup() }

        try FileManager.default.createDirectory(at: fx.envPaths.codexHome, withIntermediateDirectories: true)
        let orchestrator = fx.makeOrchestrator()
        let adapter = CodexAdapter(environmentPaths: fx.envPaths)

        let plannedBefore = try adapter.planDiff(context: orchestrator.makeContext())
        let configURL = URL(fileURLWithPath: try #require(plannedBefore.files.first?.path))

        let originalTOML = "# Keep top comment\nmodel_provider = \"openai\"\n\n[profiles.research]\nmodel = \"o3-pro\"\n"
        try Data(originalTOML.utf8).write(to: configURL)

        let userCustom = Data(#"{"schema":"codex_model_manager_custom_models.v1","models":[{"slug":"my-local-model","priority":1000}]}"#.utf8)
        try userCustom.write(to: fx.envPaths.codexCustomSource)

        #expect(adapter.detectInstalled().installed == true)
        #expect(adapter.detectInstalled().routingMode == .officialSubscription)

        let diff = try adapter.planDiff(context: orchestrator.makeContext())
        #expect(diff.hasChanges == true)
        #expect(!diff.maskedKeyPreview.contains("001122334455"))

        let firstApply = try adapter.applyAtomicallyWithBackup(context: orchestrator.makeContext())
        #expect(firstApply.status == "applied")
        #expect(try fx.posixMode(of: configURL) == 0o600)
        #expect(try fx.posixMode(of: fx.envPaths.codexCustomSource) == 0o600)
        #expect(try adapter.applyAtomicallyWithBackup(context: orchestrator.makeContext()).status == "no_change")

        let writtenTOML = try String(contentsOf: configURL, encoding: .utf8)
        #expect(writtenTOML.contains("# Keep top comment"))
        #expect(writtenTOML.contains("[profiles.research]"))
        let table = try TOMLTable(string: writtenTOML)
        #expect(table["model_provider"]?.tomlValue.string == "gflab")
        #expect(table["model_providers"]?.tomlValue.table?["gflab"]?.tomlValue.table?["base_url"]?.tomlValue.string == "https://gateway.medopl.com/v1")

        let customRoot = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fx.envPaths.codexCustomSource)) as? [String: Any])
        let slugs = ((customRoot["models"] as? [[String: Any]]) ?? []).compactMap { $0["slug"] as? String }
        #expect(slugs.contains("my-local-model"))
        #expect(slugs.contains("gpt-6.2-sol"))

        let rolledBack = try adapter.rollbackLastBackup()
        #expect(rolledBack.status == "rolled_back")
        #expect(try String(contentsOf: configURL, encoding: .utf8) == originalTOML)
        #expect(try Data(contentsOf: fx.envPaths.codexCustomSource) == userCustom)
    }

    @Test("ClaudeCodeAdapter preserves unknown fields, switches modes, enforces 0600, and rolls back on fault")
    func verifyClaudeAdapter() throws {
        let fx = try IsolatedAdapterSandbox()
        defer { fx.cleanup() }

        try FileManager.default.createDirectory(at: fx.envPaths.claudeHome, withIntermediateDirectories: true)
        let orchestrator = fx.makeOrchestrator()
        let adapter = ClaudeCodeAdapter(environmentPaths: fx.envPaths)

        let planned = try adapter.planDiff(context: orchestrator.makeContext())
        let targetFileURL = URL(fileURLWithPath: try #require(planned.files.first?.path))

        let seedDict: [String: Any] = [
            "customToggle": true,
            "env": ["USER_CUSTOM_VAR": "enabled"]
        ]
        let originalData = try JSONSerialization.data(withJSONObject: seedDict, options: [.prettyPrinted, .sortedKeys])
        try originalData.write(to: targetFileURL)

        let failingContext = orchestrator.makeContext { _ in
            throw NSError(domain: "SimulatedFault", code: 5)
        }
        #expect(throws: Error.self) {
            _ = try adapter.applyAtomicallyWithBackup(context: failingContext)
        }
        #expect(try Data(contentsOf: targetFileURL) == originalData)

        let applied = try adapter.applyAtomicallyWithBackup(context: orchestrator.makeContext())
        #expect(applied.status == "applied")
        #expect(try fx.posixMode(of: targetFileURL) == 0o600)
        #expect(adapter.detectInstalled().routingMode == .gatewayActive)

        let parsed = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: targetFileURL)) as? [String: Any])
        #expect(parsed["customToggle"] as? Bool == true)
        let env = try #require(parsed["env"] as? [String: String])
        #expect(env["USER_CUSTOM_VAR"] == "enabled")
        #expect(env.count == 3)

        #expect(try adapter.applyAtomicallyWithBackup(context: orchestrator.makeContext()).status == "no_change")

        var paused = fx.metadataStore.load()
        paused.setAgentEnabled(false, for: .claudeCode)
        try fx.metadataStore.save(paused)
        _ = try adapter.applyAtomicallyWithBackup(context: orchestrator.makeContext())
        #expect(adapter.detectInstalled().routingMode == .officialSubscription)

        let afterPause = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: targetFileURL)) as? [String: Any])
        let envAfter = try #require(afterPause["env"] as? [String: String])
        #expect(envAfter == ["USER_CUSTOM_VAR": "enabled"])
    }

    @Test("DeepSeekHarnessAdapter maintains 0600 YAML files preserving existing blocks and fault isolation")
    func verifyDSHAdapterAndIsolation() throws {
        let fx = try IsolatedAdapterSandbox()
        defer { fx.cleanup() }

        let desktopProfile = fx.envPaths.dshHome.appendingPathComponent("profiles/desktop", isDirectory: true)
        try FileManager.default.createDirectory(at: desktopProfile, withIntermediateDirectories: true)

        let patchURL = desktopProfile.appendingPathComponent("cordis.patch.yml")
        let initialPatch = "- id: custom-plugin-entry\n  config:\n    mode: workspace-write\n"
        try Data(initialPatch.utf8).write(to: patchURL)

        let renderedYAML = try DeepSeekHarnessAdapter.updateCredentialsYAML(
            original: "version: 1\nrefs:\n  OTHER_REF: keep_val\n",
            apiKey: fx.deepseekVal
        )
        #expect(renderedYAML.contains("version: 1"))
        #expect(renderedYAML.contains("OTHER_REF: keep_val"))

        let orchestrator = fx.makeOrchestrator()
        let adapter = DeepSeekHarnessAdapter(environmentPaths: fx.envPaths)

        let applied = try adapter.applyAtomicallyWithBackup(context: orchestrator.makeContext())
        #expect(applied.status == "applied")
        #expect(applied.writtenFiles.count == 2)
        for path in applied.writtenFiles {
            #expect(try fx.posixMode(of: URL(fileURLWithPath: path)) == 0o600)
        }

        let writtenPatch = try String(contentsOf: patchURL, encoding: .utf8)
        #expect(writtenPatch.contains("id: custom-plugin-entry"))
        #expect(writtenPatch.contains("@deepseek-ai/dsh-llm-deepseek-api-key"))
        #expect(writtenPatch.contains("systemPromptUpdate: in-history"))
        #expect(try adapter.applyAtomicallyWithBackup(context: orchestrator.makeContext()).status == "no_change")

        try FileManager.default.createDirectory(at: fx.envPaths.claudeHome, withIntermediateDirectories: true)
        let claudePlan = try ClaudeCodeAdapter(environmentPaths: fx.envPaths).planDiff(context: orchestrator.makeContext())
        if let claudePath = claudePlan.files.first?.path {
            try Data("malformed-json-{".utf8).write(to: URL(fileURLWithPath: claudePath))
        }
        let batchResults = orchestrator.apply(targets: [.claudeCode, .deepSeekHarness], onlyInstalled: true)
        #expect(batchResults.count == 2)
        #expect(batchResults[0].status == "failed")
        #expect(batchResults[1].status == "no_change")
    }
}
