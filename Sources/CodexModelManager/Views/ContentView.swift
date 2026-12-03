import SwiftUI

struct ContentView: View {
    @ObservedObject var store: CatalogStore
    @ObservedObject var gatewayStore: GatewayCompanionStore
    @ObservedObject var updater: AppUpdater
    @Binding var selectedRawValue: String

    private var activeDestination: SidebarDestination {
        SidebarDestination.resolve(selectedRawValue)
    }

    private var selection: Binding<SidebarDestination?> {
        Binding(
            get: { activeDestination },
            set: { selectedRawValue = ($0 ?? .gateway).rawValue }
        )
    }

    private var combinedErrorBinding: Binding<Bool> {
        Binding(
            get: { store.errorMessage != nil || gatewayStore.errorMessage != nil },
            set: {
                if !$0 {
                    store.errorMessage = nil
                    gatewayStore.errorMessage = nil
                }
            }
        )
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(
                selection: selection,
                gatewayStore: gatewayStore,
                updater: updater,
                scheduler: store.snapshot.scheduler,
                lastRunAt: store.snapshot.lastRunAt
            )
            .frame(minWidth: 215)
            .navigationSplitViewColumnWidth(min: 215, ideal: 235, max: 290)
            .clipped()
        } detail: {
            VStack(spacing: 0) {
                ModelWhitelistBannerView(gatewayStore: gatewayStore)

                if let banner = gatewayStore.statusBannerMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(banner)
                            .font(.caption)
                        Spacer()
                        Button {
                            gatewayStore.statusBannerMessage = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Color.green.opacity(0.10))
                    .overlay(alignment: .bottom) { Divider() }
                }

                detailView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .toolbar {
                ToolbarItemGroup {
                    Button {
                        gatewayStore.reloadLocalSnapshots()
                        if store.isConfigured {
                            Task { await store.refresh() }
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("刷新网关、Agent 与本地目录状态")
                    .disabled(store.isRefreshing)

                    Button {
                        Task { await gatewayStore.probeAllGroupModels() }
                    } label: {
                        if gatewayStore.isProbingModels {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "sparkles")
                        }
                    }
                    .help("探测全部分组真实模型白名单")
                    .disabled(gatewayStore.isProbingModels || gatewayStore.state.managedGroupKeys.isEmpty)

                    Button {
                        Task { await store.syncNow() }
                    } label: {
                        if store.isSyncing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                        }
                    }
                    .help("立即运行 Codex 目录同步任务")
                    .disabled(store.isSyncing || !store.isConfigured)

                    Button {
                        store.isPresentingAddModel = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("新增 Codex 自定义模型")
                    .disabled(!store.isConfigured)

                    SettingsLink {
                        Image(systemName: "gearshape")
                    }
                    .help("设置")
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .task {
            gatewayStore.reloadLocalSnapshots()
            if store.isConfigured {
                await store.refresh()
            }
        }
        .sheet(isPresented: $store.isPresentingAddModel) {
            AddModelView(
                store: store,
                templates: store.snapshot.models
            )
        }
        .alert("操作未完成", isPresented: combinedErrorBinding) {
            Button("好", role: .cancel) {
                store.errorMessage = nil
                gatewayStore.errorMessage = nil
            }
        } message: {
            Text(gatewayStore.errorMessage ?? store.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch activeDestination {
        case .gateway:
            GatewaySectionView(gatewayStore: gatewayStore)
        case .agents:
            AgentDistributionView(gatewayStore: gatewayStore)
        case .codexCatalog:
            CodexCatalogHubView(store: store)
        case .logsAndSettings:
            LogsAndSettingsHubView(
                store: store,
                gatewayStore: gatewayStore,
                updater: updater
            )
        }
    }
}
