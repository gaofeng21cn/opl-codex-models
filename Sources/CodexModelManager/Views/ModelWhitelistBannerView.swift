import CodexModelCore
import SwiftUI

struct ModelWhitelistBannerView: View {
    @ObservedObject var gatewayStore: GatewayCompanionStore
    var compact: Bool = false

    var body: some View {
        if !gatewayStore.state.pendingModelChanges.isEmpty {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .foregroundStyle(Color.accentColor)
                    .font(compact ? .callout : .title3)

                VStack(alignment: .leading, spacing: 3) {
                    Text("检测到上游分组模型白名单变更")
                        .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                    Text(gatewayStore.state.pendingModelChanges.map(\.summaryText).joined(separator: " ｜ "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(compact ? 2 : 3)
                }

                Spacer(minLength: 8)

                Button {
                    Task { await gatewayStore.syncPendingModelWhitelistChanges() }
                } label: {
                    if gatewayStore.isSyncingModelChanges {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text(compact ? "一键同步" : "一键同步至受影响 Agent")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(gatewayStore.isSyncingModelChanges)

                Button {
                    gatewayStore.dismissPendingModelChanges()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("忽略本次模型变更提示")
            }
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 8 : 10)
            .background(Color.accentColor.opacity(0.10))
            .overlay(alignment: .bottom) { Divider() }
        }
    }
}
