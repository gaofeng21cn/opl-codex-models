import Foundation

enum SidebarDestination: String, CaseIterable, Identifiable {
    case gateway
    case agents
    case codexCatalog
    case logsAndSettings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gateway: return "OPL Gateway"
        case .agents: return "Agent 配置分发"
        case .codexCatalog: return "Codex 模型目录"
        case .logsAndSettings: return "同步日志与设置"
        }
    }

    var icon: String {
        switch self {
        case .gateway: return "network.badge.shield.half.filled"
        case .agents: return "bolt.horizontal.circle"
        case .codexCatalog: return "square.stack.3d.up"
        case .logsAndSettings: return "gearshape.2"
        }
    }

    static func resolve(_ rawValue: String) -> SidebarDestination {
        if let exact = SidebarDestination(rawValue: rawValue) {
            return exact
        }
        // Seamless SceneStorage migration from legacy 0.4.x tabs
        switch rawValue {
        case "overview", "allModels", "customModels":
            return .codexCatalog
        case "logs":
            return .logsAndSettings
        default:
            return .gateway
        }
    }
}
