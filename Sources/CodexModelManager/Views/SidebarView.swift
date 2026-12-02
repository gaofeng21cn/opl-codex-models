import OPLMacMenuBarKit
import SwiftUI

struct SidebarView: View {
    @Binding var selection: SidebarDestination?
    @ObservedObject var updater: AppUpdater
    let scheduler: SchedulerSnapshot
    let lastRunAt: Date?

    var body: some View {
        List(selection: $selection) {
            Section {
                ForEach(SidebarDestination.allCases) { destination in
                    Label(destination.title, systemImage: destination.icon)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .tag(destination)
                }
            }

            Section("同步任务") {
                HStack(spacing: 8) {
                    Circle()
                        .fill(scheduler.isHealthy ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(scheduler.isHealthy ? "运行正常" : "需要检查")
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
        .navigationTitle("模型目录")
    }

    private var lastRunLabel: String {
        guard let lastRunAt else { return "尚无执行时间" }
        return AppFormatters.timestamp.string(from: lastRunAt)
    }
}
