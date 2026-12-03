import CodexModelCore
import SwiftUI

enum LogsAndSettingsSubtab: String, CaseIterable, Identifiable {
    case gatewayLogs
    case codexLogs
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gatewayLogs: return "网关与分发日志"
        case .codexLogs: return "Codex 同步日志"
        case .settings: return "路径与系统设置"
        }
    }
}

struct LogsAndSettingsHubView: View {
    @ObservedObject var store: CatalogStore
    @ObservedObject var gatewayStore: GatewayCompanionStore
    @ObservedObject var updater: AppUpdater
    @State private var selectedTab: LogsAndSettingsSubtab = .gatewayLogs

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("面板", selection: $selectedTab) {
                    ForEach(LogsAndSettingsSubtab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 420)

                Spacer()

                Text("全部日志均已自动执行 sk-* / Token 脱敏保护")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.bar)

            Divider()

            switch selectedTab {
            case .gatewayLogs:
                GatewayDiagnosticLogsView(entries: gatewayStore.state.diagnosticLogs)
            case .codexLogs:
                SyncLogView(records: store.snapshot.records)
            case .settings:
                ScrollView {
                    SettingsView(store: store, updater: updater)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("同步日志与设置")
    }
}

private struct GatewayDiagnosticLogsView: View {
    let entries: [GatewayDiagnosticLogEntry]

    var body: some View {
        if entries.isEmpty {
            ContentUnavailableView(
                "尚无网关与分发记录",
                systemImage: "doc.text.below.ecg",
                description: Text("执行登录、模型探测、Agent 配置分发或回滚后，脱敏操作记录将显示在此处。")
            )
        } else {
            List(entries) { entry in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon(for: entry.level))
                        .foregroundStyle(color(for: entry.level))
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(entry.category)
                                .font(.caption.monospaced().weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(.quaternary, in: Capsule())
                            Text(AppFormatters.timestamp.string(from: entry.timestamp))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(entry.message)
                            .font(.callout)
                            .textSelection(.enabled)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func icon(for level: String) -> String {
        switch level {
        case "error": return "xmark.octagon.fill"
        case "warning": return "exclamationmark.triangle.fill"
        default: return "checkmark.circle.fill"
        }
    }

    private func color(for level: String) -> Color {
        switch level {
        case "error": return .red
        case "warning": return .orange
        default: return .green
        }
    }
}
