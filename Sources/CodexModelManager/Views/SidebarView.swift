import OPLMacMenuBarKit
import SwiftUI

struct SidebarView: View {
    @Binding var selection: SidebarDestination?
    @ObservedObject var gatewayStore: GatewayCompanionStore
    @ObservedObject var updater: AppUpdater
    let scheduler: SchedulerSnapshot
    let lastRunAt: Date?

    var body: some View {
        List(selection: $selection) {
            Section("控制面") {
                ForEach(SidebarDestination.allCases) { destination in
                    HStack {
                        Label(destination.title, systemImage: destination.icon)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        if destination == .gateway, gatewayStore.hasPendingModelChanges {
                            Circle()
                                .fill(Color.accentColor)
                                .frame(width: 7, height: 7)
                        } else if destination == .agents {
                            Text("\(gatewayStore.gatewayActiveAgentCount)/\(gatewayStore.installedAgentCount)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tag(destination)
                }
            }

            Section("网关与后台状态") {
                HStack(spacing: 8) {
                    Circle()
                        .fill(gatewayStore.isSignedIn ? Color.green : Color.secondary)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(gatewayStore.isSignedIn ? "OPL Gateway 已登录" : "OPL Gateway 未登录")
                            .lineLimit(1)
                        Text("\(gatewayStore.state.managedGroupKeys.count) 组密钥已托管")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 8) {
                    Circle()
                        .fill(scheduler.isHealthy ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(scheduler.isHealthy ? "LaunchAgent 正常" : "同步任务待检查")
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(lastRunLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                OPLMenuBarUpdateBanner(updater: updater)
                Text(updater.currentVersionLabel)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
        }
        .navigationTitle("OPL Gateway Companion")
    }

    private var lastRunLabel: String {
        guard let lastRunAt else { return "尚无执行时间" }
        return AppFormatters.timestamp.string(from: lastRunAt)
    }
}
