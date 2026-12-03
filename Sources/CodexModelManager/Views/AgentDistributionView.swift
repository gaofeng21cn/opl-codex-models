import CodexModelCore
import SwiftUI

struct AgentDistributionView: View {
    @ObservedObject var gatewayStore: GatewayCompanionStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection

                VStack(spacing: 14) {
                    ForEach(AgentTargetID.allCases) { targetID in
                        AgentTargetCardView(
                            targetID: targetID,
                            gatewayStore: gatewayStore
                        )
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1_120, alignment: .leading)
        }
        .navigationTitle("Agent 配置分发")
        .sheet(
            item: Binding(
                get: { gatewayStore.previewingDiff.map(IdentifiableDiffWrapper.init) },
                set: { if $0 == nil { gatewayStore.previewingDiff = nil } }
            )
        ) { wrapper in
            AgentDiffPreviewSheet(
                diff: wrapper.diff,
                onApply: {
                    let target = wrapper.diff.targetID
                    gatewayStore.previewingDiff = nil
                    Task { await gatewayStore.applyAgent(target) }
                },
                onClose: {
                    gatewayStore.previewingDiff = nil
                }
            )
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("本机多 Agent 原子配置分发")
                    .font(.title2.weight(.semibold))
                Text("写前自动生成带时间戳快照，敏感文件强制 0600 权限；不架设常驻代理，绝不覆盖各 Agent 官方订阅登录态。")
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 10) {
                Button {
                    Task { await gatewayStore.verifyAllInstalledAgents() }
                } label: {
                    if gatewayStore.isCheckingAllAgents {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("全部连通体检", systemImage: "stethoscope")
                    }
                }
                .disabled(gatewayStore.isCheckingAllAgents)

                Button {
                    Task { await gatewayStore.applyAllInstalledAgents() }
                } label: {
                    if gatewayStore.isApplyingAllAgents {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("一键同步全部已安装 Agent", systemImage: "bolt.horizontal.circle.fill")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(gatewayStore.isApplyingAllAgents)
            }
        }
    }
}

private struct IdentifiableDiffWrapper: Identifiable {
    let diff: AgentPlanDiff
    var id: String { diff.targetID.rawValue }
}

private struct AgentTargetCardView: View {
    let targetID: AgentTargetID
    @ObservedObject var gatewayStore: GatewayCompanionStore

    var body: some View {
        let status = gatewayStore.installationStatuses[targetID]
        let diff = gatewayStore.planDiffs[targetID]
        let pref = gatewayStore.state.agentPreferences[targetID.rawValue]
        let report = gatewayStore.connectivityReports[targetID]
        let isBusy = gatewayStore.activeAgentOperations.contains(targetID)
        let isEnabled = gatewayStore.state.isAgentEnabled(targetID)

        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: iconName(for: targetID))
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .frame(width: 26)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(targetID.displayName)
                                .font(.headline)

                            if let status {
                                StatusBadge(
                                    title: status.installed ? "已安装" : "未检测到",
                                    color: status.installed ? .green : .secondary,
                                    systemImage: status.installed ? "checkmark.circle.fill" : "questionmark.circle"
                                )
                                StatusBadge(
                                    title: status.routingMode.displayTitle,
                                    color: status.routingMode == .gatewayActive ? .blue : .orange,
                                    systemImage: status.routingMode == .gatewayActive ? "network" : "person.crop.circle"
                                )
                            }
                            if diff?.hasChanges == true {
                                StatusBadge(
                                    title: "有待应用变更",
                                    color: .purple,
                                    systemImage: "pencil.circle.fill"
                                )
                            }
                        }

                        Text("协议分组：\(targetID.requiredGroupSlug) · 绑定密钥：\(diff?.maskedKeyPreview ?? "未配置")")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Toggle(
                        isEnabled ? "启用网关模式" : "官方订阅模式",
                        isOn: Binding(
                            get: { gatewayStore.state.isAgentEnabled(targetID) },
                            set: { gatewayStore.setAgentGatewayEnabled($0, for: targetID) }
                        )
                    )
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }

                if let models = diff?.modelWhitelist, !models.isEmpty {
                    FlowModelBadges(
                        models: models,
                        isProbed: gatewayStore.state.modelCache[targetID.requiredGroupSlug] != nil
                    )
                }

                if let detected = status?.detectedPaths, !detected.isEmpty {
                    Text("检测路径：\(detected.joined(separator: " · "))")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                }

                if let report {
                    HStack(spacing: 8) {
                        Image(systemName: report.ok ? "checkmark.seal.fill" : "xmark.octagon.fill")
                            .foregroundStyle(report.ok ? .green : .red)
                        Text(report.message)
                            .font(.caption)
                            .foregroundStyle(report.ok ? Color.primary : Color.red)
                        if let acpOK = report.acpConvergenceVerified {
                            Text(acpOK ? "ACP 白名单收敛已验证" : "ACP 校验异常")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background((acpOK ? Color.green : Color.red).opacity(0.15), in: Capsule())
                        }
                        Spacer()
                        Text("\(report.latencyMs) ms")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                } else if let summary = pref?.lastVerificationSummary, let ok = pref?.lastVerificationOK {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(ok ? Color.green : Color.orange)
                            .frame(width: 6, height: 6)
                        Text("上次体检：\(summary)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                HStack(spacing: 10) {
                    Button {
                        gatewayStore.openDiffPreview(for: targetID)
                    } label: {
                        Label("Diff 预览", systemImage: "doc.text.magnifyingglass")
                    }
                    .controlSize(.small)

                    Button {
                        Task { await gatewayStore.verifyAgentConnectivity(targetID) }
                    } label: {
                        Label("连通体检", systemImage: "waveform.path.ecg")
                    }
                    .controlSize(.small)
                    .disabled(isBusy)

                    Button {
                        Task { await gatewayStore.rollbackAgent(targetID) }
                    } label: {
                        Label("还原最近备份", systemImage: "arrow.uturn.backward.circle")
                    }
                    .controlSize(.small)
                    .disabled(isBusy)

                    Spacer()

                    if let appliedAt = pref?.lastAppliedAt {
                        Text("最近应用：\(AppFormatters.timestamp.string(from: appliedAt))")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    Button {
                        Task { await gatewayStore.applyAgent(targetID) }
                    } label: {
                        if isBusy {
                            ProgressView().controlSize(.small)
                        } else {
                            Label(isEnabled ? "应用网关配置" : "应用切回官方", systemImage: "square.and.arrow.down")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(isBusy)
                }
            }
            .padding(6)
        }
    }

    private func iconName(for id: AgentTargetID) -> String {
        switch id {
        case .codex: return "terminal.fill"
        case .claudeCode: return "sparkles.tv.fill"
        case .deepSeekHarness: return "cpu.fill"
        case .crommaCode: return "point.3.connected.trianglepath.dotted"
        case .agy: return "bolt.shield.fill"
        }
    }
}

private struct AgentDiffPreviewSheet: View {
    let diff: AgentPlanDiff
    let onApply: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(diff.targetName) · 脱敏变更预览")
                        .font(.title3.weight(.semibold))
                    Text("目标模式：\(diff.desiredEnabled ? "启用 OPL Gateway" : "暂停切回官方订阅") · 分组密钥：\(diff.maskedKeyPreview)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadge(
                    title: diff.hasChanges ? "有变更" : "无差异",
                    color: diff.hasChanges ? .blue : .green,
                    systemImage: diff.hasChanges ? "pencil.circle.fill" : "checkmark.circle.fill"
                )
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if diff.files.isEmpty {
                        ContentUnavailableView("当前无可预览的文件写入项", systemImage: "doc.questionmark")
                            .frame(height: 140)
                    } else {
                        ForEach(diff.files) { file in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(actionLabel(file.action))
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(actionColor(file.action).opacity(0.16), in: Capsule())
                                        .foregroundStyle(actionColor(file.action))

                                    Text("权限 \(file.permissionsOctal)")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)

                                    Spacer()
                                }
                                Text(file.path)
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                                Text(file.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 7))
                        }
                    }

                    if !diff.notes.isEmpty {
                        GroupBox("安全与防覆盖保护") {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(diff.notes, id: \.self) { note in
                                    Label(note, systemImage: "checkmark.shield")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(4)
                        }
                    }
                }
            }

            Divider()

            HStack {
                Button("关闭", role: .cancel, action: onClose)
                Spacer()
                Button("备份并原子应用", action: onApply)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 460)
    }

    private func actionLabel(_ raw: String) -> String {
        switch raw {
        case "create": return "新建文件"
        case "update": return "原子替换"
        default: return "保持不变"
        }
    }

    private func actionColor(_ raw: String) -> Color {
        switch raw {
        case "create": return .green
        case "update": return .blue
        default: return .secondary
        }
    }
}
