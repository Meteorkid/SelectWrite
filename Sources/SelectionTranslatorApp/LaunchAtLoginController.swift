import Combine
import Foundation
import ServiceManagement

struct LaunchAtLoginPresentation {
    let isEnabled: Bool
    let statusText: String
    let errorMessage: String?
}

/// Wraps `SMAppService.mainApp` so the settings UI can show the real login-item
/// status instead of a local toggle that can drift from System Settings.
@MainActor
final class LaunchAtLoginController: ObservableObject {
    @Published private(set) var isEnabled = false
    @Published private(set) var statusText = "未启用"
    @Published private(set) var errorMessage: String?

    init() {
        refresh()
    }

    func refresh() {
        let presentation = Self.presentation(for: SMAppService.mainApp.status)
        isEnabled = presentation.isEnabled
        statusText = presentation.statusText
        errorMessage = presentation.errorMessage
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refresh()
        } catch {
            refresh()
            errorMessage = "设置登录项失败：\(error.localizedDescription)"
        }
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    nonisolated static func presentation(for status: SMAppService.Status) -> LaunchAtLoginPresentation {
        switch status {
        case .enabled:
            return LaunchAtLoginPresentation(
                isEnabled: true,
                statusText: "已启用",
                errorMessage: nil
            )
        case .requiresApproval:
            return LaunchAtLoginPresentation(
                isEnabled: false,
                statusText: "等待系统批准",
                errorMessage: "请在系统设置 → 通用 → 登录项中允许 SelectionTranslator。"
            )
        case .notRegistered:
            return LaunchAtLoginPresentation(
                isEnabled: false,
                statusText: "未启用",
                errorMessage: nil
            )
        case .notFound:
            return LaunchAtLoginPresentation(
                isEnabled: false,
                statusText: "不可用",
                errorMessage: "请把 App 放到“应用程序”文件夹后再启用登录启动。"
            )
        @unknown default:
            return LaunchAtLoginPresentation(
                isEnabled: false,
                statusText: "未知状态",
                errorMessage: nil
            )
        }
    }
}
