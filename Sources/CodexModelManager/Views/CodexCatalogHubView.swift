import SwiftUI

enum CodexCatalogSubtab: String, CaseIterable, Identifiable {
    case allModels
    case customModels
    case overview

    var id: String { rawValue }

    var title: String {
        switch self {
        case .allModels: return "全部模型"
        case .customModels: return "自定义模型"
        case .overview: return "目录概览"
        }
    }
}

struct CodexCatalogHubView: View {
    @ObservedObject var store: CatalogStore
    @State private var selectedTab: CodexCatalogSubtab = .allModels

    var body: some View {
        Group {
            if store.isConfigured {
                VStack(spacing: 0) {
                    HStack {
                        Picker("视图", selection: $selectedTab) {
                            ForEach(CodexCatalogSubtab.allCases) { tab in
                                Text(tab.title).tag(tab)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 340)

                        Spacer()

                        Text("官方 \(store.snapshot.officialModels.count) · 自定义 \(store.snapshot.customModels.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.bar)

                    Divider()

                    switch selectedTab {
                    case .allModels:
                        ModelListView(
                            store: store,
                            title: "全部模型",
                            subtitle: "OpenAI 官方目录与本机自定义模型的当前合并结果",
                            models: store.snapshot.models
                        )
                    case .customModels:
                        ModelListView(
                            store: store,
                            title: "自定义模型",
                            subtitle: "由权威自定义源维护，优先级位于官方模型之后",
                            models: store.snapshot.customModels,
                            addAction: { store.isPresentingAddModel = true }
                        )
                    case .overview:
                        OverviewView(store: store)
                    }
                }
            } else {
                SetupView(store: store)
            }
        }
        .navigationTitle("Codex 模型目录")
    }
}
