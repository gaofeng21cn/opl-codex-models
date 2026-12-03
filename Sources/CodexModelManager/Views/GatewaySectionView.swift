import CodexModelCore
import SwiftUI

struct GatewaySectionView: View {
    @ObservedObject var gatewayStore: GatewayCompanionStore
    @State private var emailInput: String = ""
    @State private var passwordInput: String = ""
    @State private var customBaseURL: String = ""
    @State private var showEndpointOverride = false

    private let metricColumns = [
        GridItem(.flexible(minimum: 160), spacing: 12),
        GridItem(.flexible(minimum: 160), spacing: 12),
        GridItem(.flexible(minimum: 160), spacing: 12),
        GridItem(.flexible(minimum: 160), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerRow

                if gatewayStore.isSignedIn || gatewayStore.state.account != nil {
                    accountOverviewSection
                } else {
                    loginCardSection
                }

                protocolGroupsSection
            }
            .padding(24)
            .frame(maxWidth: 1_120, alignment: .leading)
        }
        .navigationTitle("OPL Gateway")
        .onAppear {
            if emailInput.isEmpty, let existing = gatewayStore.state.account?.profile.email {
                emailInput = existing
            }
            if customBaseURL.isEmpty {
                customBaseURL = gatewayStore.state.controlBaseURL
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("OPL Gateway 控制面")
                    .font(.title2.weight(.semibold))
                Text("托管多协议分组 API Key、查看余额用量，并实时探测各渠道真实可用模型白名单。")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            StatusBadge(
                title: gatewayStore.isSignedIn ? "会话已连接" : "未登录",
                color: gatewayStore.isSignedIn ? .green : .secondary,
                systemImage: gatewayStore.isSignedIn ? "checkmark.shield.fill" : "person.crop.circle.badge.questionmark"
            )
        }
    }

    private var loginCardSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                Text("使用 OPL Gateway 账户登录，密码仅用于换取会话令牌存入 macOS 钥匙串，绝不落盘保存明文密码。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                    GridRow {
                        Text("账户邮箱")
                            .frame(width: 80, alignment: .leading)
                        TextField("name@example.com", text: $emailInput)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 360)
                    }
                    GridRow {
                        Text("登录密码")
                            .frame(width: 80, alignment: .leading)
                        SecureField("输入密码（不落盘保存）", text: $passwordInput)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 360)
                            .onSubmit { submitLogin() }
                    }
                }

                DisclosureGroup("控制面端点设置", isExpanded: $showEndpointOverride) {
                    HStack(spacing: 8) {
                        TextField(OPLGatewayControlClient.defaultControlBaseURL, text: $customBaseURL)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption.monospaced())
                        Button("恢复默认") {
                            customBaseURL = OPLGatewayControlClient.defaultControlBaseURL
                        }
                        .controlSize(.small)
                    }
                    .padding(.top, 6)
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    Button {
                        submitLogin()
                    } label: {
                        if gatewayStore.isSigningIn {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("登录并认领本机分组密钥", systemImage: "key.fill")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        gatewayStore.isSigningIn
                            || emailInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || passwordInput.isEmpty
                    )

                    Text("主机标识：\(gatewayStore.state.hostIdentifier)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("登录 OPL Gateway", systemImage: "person.badge.key.fill")
        }
    }

    private var accountOverviewSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupBox {
                HStack(alignment: .center, spacing: 16) {
                    Image(systemName: "person.crop.circle.fill.badge.checkmark")
                        .font(.system(size: 32))
                        .foregroundStyle(.tint)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(gatewayStore.state.account?.profile.displayName
                                 ?? gatewayStore.state.account?.profile.email
                                 ?? "已登录账户")
                                .font(.headline)
                            if let status = gatewayStore.state.account?.profile.status {
                                StatusBadge(
                                    title: status == "active" ? "正常" : status,
                                    color: status == "active" ? .green : .orange,
                                    systemImage: "circle.fill"
                                )
                            }
                        }
                        Text(gatewayStore.state.account?.profile.email ?? gatewayStore.state.controlBaseURL)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("本机标识：\(gatewayStore.state.hostIdentifier) · 端点：\(gatewayStore.state.inferenceOrigin)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)
                    }

                    Spacer()

                    Button {
                        Task { await gatewayStore.refreshGatewayAccountAndGroups() }
                    } label: {
                        if gatewayStore.isRefreshingGateway {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("刷新账户", systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(gatewayStore.isRefreshingGateway)

                    Button(role: .destructive) {
                        passwordInput = ""
                        Task { await gatewayStore.signOut() }
                    } label: {
                        Label("注销", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
                .padding(6)
            } label: {
                Label("账号概览", systemImage: "person.text.rectangle")
            }

            LazyVGrid(columns: metricColumns, spacing: 12) {
                GatewayStatTile(
                    title: "账户余额",
                    value: formattedCurrency(
                        gatewayStore.state.account?.profile.balanceAmount,
                        currency: gatewayStore.state.account?.profile.balanceCurrency ?? "USD"
                    ),
                    icon: "creditcard.fill"
                )
                GatewayStatTile(
                    title: "今日消耗 / 费用",
                    value: formattedUsagePair(
                        tokens: gatewayStore.state.account?.usage?.todayTokens,
                        cost: gatewayStore.state.account?.usage?.todayCost,
                        currency: gatewayStore.state.account?.usage?.currency ?? "USD"
                    ),
                    icon: "bolt.fill"
                )
                GatewayStatTile(
                    title: "累计消耗 / 费用",
                    value: formattedUsagePair(
                        tokens: gatewayStore.state.account?.usage?.totalTokens,
                        cost: gatewayStore.state.account?.usage?.totalCost,
                        currency: gatewayStore.state.account?.usage?.currency ?? "USD"
                    ),
                    icon: "chart.bar.fill"
                )
                GatewayStatTile(
                    title: "就绪分组密钥",
                    value: "\(gatewayStore.state.managedGroupKeys.count) / \(displayedGroupSlugs.count)",
                    icon: "key.horizontal.fill"
                )
            }
        }
    }

    private var protocolGroupsSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("按协议分组签发与托管独立 sk-* 密钥（存储在 macOS 钥匙串），并直接向分组端点探测真实开放模型。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if gatewayStore.isSignedIn {
                        Button {
                            Task { await gatewayStore.claimAllAuthorizedGroupKeys() }
                        } label: {
                            Label("一键认领全部分组 Key", systemImage: "key.viewfinder")
                        }
                        .controlSize(.small)
                        .disabled(gatewayStore.activeGroupOperation != nil)
                    }

                    Button {
                        Task { await gatewayStore.probeAllGroupModels() }
                    } label: {
                        if gatewayStore.isProbingModels {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("全部刷新模型白名单", systemImage: "sparkles")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(gatewayStore.isProbingModels || gatewayStore.state.managedGroupKeys.isEmpty)
                }

                Divider()

                ForEach(displayedGroupSlugs, id: \.self) { slug in
                    GatewayGroupRowView(
                        slug: slug,
                        gatewayStore: gatewayStore
                    )
                    if slug != displayedGroupSlugs.last {
                        Divider()
                    }
                }
            }
            .padding(6)
        } label: {
            Label("协议分组与实时模型白名单", systemImage: "network")
        }
    }

    private var displayedGroupSlugs: [String] {
        var slugs = GatewayGroupCatalog.knownGroups.map(\.slug)
        for group in gatewayStore.state.availableGroups where !slugs.contains(group.slug) {
            slugs.append(group.slug)
        }
        return slugs
    }

    private func submitLogin() {
        let email = emailInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let pwd = passwordInput
        let endpoint = customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        passwordInput = ""
        Task {
            await gatewayStore.signIn(
                email: email,
                password: pwd,
                customBaseURL: endpoint.isEmpty ? nil : endpoint
            )
        }
    }

    private func formattedCurrency(_ amount: Double?, currency: String) -> String {
        guard let amount else { return "—" }
        let symbol = currency.uppercased() == "CNY" ? "¥" : "$"
        return String(format: "%@%.2f", symbol, amount)
    }

    private func formattedUsagePair(tokens: Int64?, cost: Double?, currency: String) -> String {
        let tokenPart: String
        if let tokens {
            if tokens >= 1_000_000 {
                tokenPart = String(format: "%.1fM tok", Double(tokens) / 1_000_000.0)
            } else if tokens >= 1_000 {
                tokenPart = String(format: "%.1fK tok", Double(tokens) / 1_000.0)
            } else {
                tokenPart = "\(tokens) tok"
            }
        } else {
            tokenPart = "—"
        }
        if let cost {
            let symbol = currency.uppercased() == "CNY" ? "¥" : "$"
            return "\(tokenPart) · \(String(format: "%@%.2f", symbol, cost))"
        }
        return tokenPart
    }
}

private struct GatewayGroupRowView: View {
    let slug: String
    @ObservedObject var gatewayStore: GatewayCompanionStore

    var body: some View {
        let descriptor = GatewayGroupCatalog.descriptor(forSlugOrLabel: slug)
        let available = gatewayStore.state.availableGroups.first(where: { $0.slug == slug })
        let keyMeta = gatewayStore.state.managedGroupKeys[slug]
        let cache = gatewayStore.state.modelCache[slug]
        let models = gatewayStore.state.effectiveModels(forGroupSlug: slug)

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                Text(available?.label ?? descriptor.displayName)
                    .font(.headline)

                Text(descriptor.discoveryKind == .geminiNative ? "GET /v1beta/models" : "GET /v1/models")
                    .font(.caption2.monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())

                if let rate = available?.rateMultiplier {
                    Text(String(format: "倍率 %.2fx", rate))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if keyMeta != nil {
                    StatusBadge(title: "Key 已托管", color: .green, systemImage: "key.fill")
                } else if available != nil {
                    StatusBadge(title: "待认领", color: .orange, systemImage: "key")
                } else {
                    StatusBadge(title: "未授权 / 离线", color: .secondary, systemImage: "minus.circle")
                }

                Spacer()

                if gatewayStore.isSignedIn {
                    Menu {
                        Button("认领已有或创建本机分组 Key") {
                            Task { await gatewayStore.claimOrCreateKey(forGroupSlug: slug, forceCreateNew: false) }
                        }
                        Button("强制新建独立本机分组 Key") {
                            Task { await gatewayStore.claimOrCreateKey(forGroupSlug: slug, forceCreateNew: true) }
                        }
                    } label: {
                        Label(keyMeta == nil ? "认领/新建 Key" : "管理 Key", systemImage: "key.horizontal")
                    }
                    .controlSize(.small)
                    .disabled(gatewayStore.activeGroupOperation != nil)
                }

                Button {
                    Task { await gatewayStore.probeModels(forGroupSlug: slug) }
                } label: {
                    Label("刷新模型", systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
                .disabled(keyMeta == nil || gatewayStore.isProbingModels)
            }

            HStack(spacing: 14) {
                Text("脱敏密钥：\(keyMeta?.maskedKey ?? "未配置")")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                if let keyName = keyMeta?.name {
                    Text("名称：\(keyName)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                if let probedAt = cache?.probedAt {
                    Text("探测时间：\(AppFormatters.timestamp.string(from: probedAt))")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            if !models.isEmpty {
                FlowModelBadges(models: models, isProbed: cache != nil)
            } else {
                Text("暂无可用模型记录")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            if let lastError = cache?.lastError {
                Text("离线保留缓存提示：\(lastError)")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }
}

struct FlowModelBadges: View {
    let models: [String]
    let isProbed: Bool

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(models, id: \.self) { model in
                    HStack(spacing: 4) {
                        Image(systemName: isProbed ? "checkmark.seal.fill" : "cube")
                            .font(.system(size: 9))
                            .foregroundStyle(isProbed ? Color.accentColor : Color.secondary)
                        Text(model)
                            .font(.caption.monospaced())
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(isProbed ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 5))
                }
            }
        }
    }
}

private struct GatewayStatTile: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.headline.monospacedDigit())
                    .lineLimit(1)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(minHeight: 68)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(.separator.opacity(0.6))
        }
    }
}
