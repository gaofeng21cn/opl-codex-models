@testable import CodexModelCore
import Foundation
import Testing

@Suite("CrommaCode & AGY Adapters + ACP Model Convergence")
struct AgentAdaptersCrommaAgyTests {
    @Test("CrommaCodeAdapter & AgyAdapter preserve Google subscription, enforce 0600 no-newline key files, and pass ACP self-test + stdio convergence")
    func crommaAndAgyContract() async throws {
        let fx = try IsolatedAdapterSandbox()
        defer { fx.cleanup() }

        let agentsDir = fx.envPaths.crommaHome.appendingPathComponent("agents", isDirectory: true)
        try FileManager.default.createDirectory(at: agentsDir, withIntermediateDirectories: true)

        let agentProvidersURL = agentsDir.appendingPathComponent("providers.json")
        let googleSubJSON = """
        {
          "providers": [
            {
              "id": "antigravity",
              "vendor": "antigravity",
              "name": "Antigravity (Official Google Subscription)",
              "authMode": "google-oauth",
              "enabled": true
            }
          ]
        }
        """
        try Data(googleSubJSON.utf8).write(to: agentProvidersURL)

        let mockAgyURL = fx.envPaths.executableSearchPaths[0].appendingPathComponent("agy")
        let mockAgyStub = """
        #!/bin/sh
        if [ "$1" = "acp" ]; then
          while IFS= read -r line; do
            printf '%s\\n' "$line" | /usr/bin/python3 -c 'import json,sys; req=json.load(sys.stdin); print(json.dumps({"jsonrpc":"2.0","id":req.get("id"),"result":{"receivedModel":req.get("params",{}).get("model"),"models":{"currentModelId":"gemini-2.5-pro-old","availableModels":[{"modelId":"gemini-2.5-pro-old"},{"modelId":"gemini-4-neon"}]}}}))'
          done
          exit 0
        fi
        printf '{"base":"%s","gcp":"%s"}\\n' "$GOOGLE_GEMINI_BASE_URL" "$GOOGLE_CLOUD_PROJECT"
        """
        try Data(mockAgyStub.utf8).write(to: mockAgyURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mockAgyURL.path)

        let orchestrator = fx.makeOrchestrator()
        let crommaAdapter = CrommaCodeAdapter(environmentPaths: fx.envPaths)
        let agyAdapter = AgyAdapter(environmentPaths: fx.envPaths)

        #expect(crommaAdapter.detectInstalled().installed == true)
        #expect(agyAdapter.detectInstalled().installed == true)

        let applied = try crommaAdapter.applyAtomicallyWithBackup(context: orchestrator.makeContext())
        #expect(applied.status == "applied")
        #expect(try crommaAdapter.applyAtomicallyWithBackup(context: orchestrator.makeContext()).status == "no_change")

        let geminiKeyFile = fx.envPaths.crommaHome.appendingPathComponent("keys/agent.antigravity-opl-gateway.apiKey.key")
        let providerKeyFile = fx.envPaths.crommaHome.appendingPathComponent("keys/provider.opl-gateway.apiKey.key")
        let wrapperScript = fx.envPaths.crommaHome.appendingPathComponent("bin/agy-opl-gateway")

        #expect(try fx.posixMode(of: geminiKeyFile) == 0o600)
        #expect(try fx.posixMode(of: providerKeyFile) == 0o600)
        #expect(try fx.posixMode(of: wrapperScript) == 0o755)

        let rawBytes = try Data(contentsOf: geminiKeyFile)
        #expect(!rawBytes.contains(0x0A))
        #expect(String(data: rawBytes, encoding: .utf8) == fx.geminiVal)

        // Original Google `antigravity` vendor instance MUST remain untouched!
        let providersRoot = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: agentProvidersURL)) as? [String: Any])
        let list = try #require(providersRoot["providers"] as? [[String: Any]])
        #expect(list.count == 2)
        #expect(list.contains { ($0["id"] as? String) == "antigravity" && ($0["authMode"] as? String) == "google-oauth" })
        #expect(list.contains { ($0["id"] as? String) == "antigravity-opl-gateway" && ($0["models"] as? [String]) == ["gemini-4-neon"] })

        // Self-test + GCP env stripping check
        let selfTest = AgyGatewayScriptBuilder.verifyWrapperSelfTest(scriptURL: wrapperScript)
        #expect(selfTest.ok == true)
        #expect(selfTest.allowedModels == ["gemini-4-neon"])

        let directExec = try ProcessRunner.run(
            wrapperScript,
            arguments: ["--version"],
            environment: [
                "AGY_REAL_BIN": mockAgyURL.path,
                "GOOGLE_CLOUD_PROJECT": "must-be-cleared"
            ]
        )
        #expect(directExec.exitCode == 0)
        let directObj = try #require(JSONSerialization.jsonObject(with: Data(directExec.standardOutput.utf8)) as? [String: String])
        #expect(directObj["base"] == "https://gateway.medopl.com")
        #expect(directObj["gcp"] == "")

        // Full end-to-end ACP stdio `session/new` & `session/load` convergence test
        let acpRun = try ProcessRunner.run(
            URL(fileURLWithPath: "/bin/sh"),
            arguments: [
                "-c",
                """
                printf '%s\\n%s\\n' \
                  '{"jsonrpc":"2.0","id":1,"method":"session/new","params":{"model":"gemini-2.5-pro-old"}}' \
                  '{"jsonrpc":"2.0","id":2,"method":"session/load","params":{"sessionId":"s1"}}' \
                | AGY_REAL_BIN="\(mockAgyURL.path)" "\(wrapperScript.path)" acp
                """
            ]
        )
        #expect(acpRun.exitCode == 0)
        let outLines = acpRun.standardOutput.split(separator: "\n")
        #expect(outLines.count == 2)
        for line in outLines {
            let parsed = try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            let result = try #require(parsed["result"] as? [String: Any])
            #expect(result["receivedModel"] as? String == "gemini-4-neon")
            let modelsObj = try #require(result["models"] as? [String: Any])
            #expect(modelsObj["currentModelId"] as? String == "gemini-4-neon")
            let avail = try #require(modelsObj["availableModels"] as? [[String: Any]])
            #expect(avail.map { $0["modelId"] as? String } == ["gemini-4-neon"])
        }

        let doctor = await agyAdapter.verifyConnectivity(
            context: orchestrator.makeContext(),
            transport: orchestrator.transport
        )
        #expect(doctor.ok == true)
        #expect(doctor.acpConvergenceVerified == true)
    }
}
