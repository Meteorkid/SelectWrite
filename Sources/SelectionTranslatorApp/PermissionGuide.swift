import AppKit
import SwiftUI

enum SetupPermission: CaseIterable {
    case accessibility, screenRecording

    var title: String { self == .accessibility ? "辅助功能" : "屏幕录制" }
    var icon: String { self == .accessibility ? "accessibility" : "viewfinder" }
    var usage: String {
        self == .accessibility ? "读取选区、原位替换和 Tab 补全" : "仅截图识字（OCR）需要，可跳过"
    }

    var destination: String {
        self == .accessibility ? "辅助功能（部分系统称「设备控制和数据访问」）" : "屏幕录制或「屏幕与系统音频录制」"
    }

    var granted: Bool {
        switch self {
        case .accessibility: return Permissions.isAccessibilityTrusted(prompt: false)
        case .screenRecording: return Permissions.hasScreenRecordingPermission()
        }
    }

    @MainActor func openSettings() {
        switch self {
        case .accessibility: Permissions.openAccessibilitySettings()
        case .screenRecording: Permissions.openScreenRecordingSettings()
        }
    }

    // Only run in response to the explicit request button in the helper.
    @MainActor func request() {
        switch self {
        case .accessibility: Permissions.isAccessibilityTrusted(prompt: true)
        case .screenRecording: Permissions.requestScreenRecordingPermission()
        }
    }
}

@MainActor
final class PermissionAssistant: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = PermissionAssistant()
    @Published private(set) var allowed = Set(SetupPermission.allCases.filter(\.granted))
    private var panel: NSPanel?

    func refresh() {
        let current = Set(SetupPermission.allCases.filter(\.granted))
        if current != allowed { allowed = current }
    }

    func recheck() {
        refresh()
        AppState.shared?.applyPermissionChanges()
    }

    func open(_ permission: SetupPermission) {
        refresh()
        panel?.close()
        let root = NSHostingView(rootView: PermissionHelper(permission: permission))
        let size = root.fittingSize
        let window = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.isFloatingPanel = true
        window.level = .floating
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.title = "\(AppVersion.englishName) · \(permission.title)"
        window.contentView = root
        window.delegate = self
        if let frame = (NSApp.keyWindow?.screen ?? NSScreen.main)?.visibleFrame {
            window.setFrameTopLeftPoint(NSPoint(x: frame.minX + 14, y: frame.maxY - 30))
        }
        panel = window
        permission.openSettings()
        window.orderFrontRegardless()
    }

    func dismiss() { panel?.close() }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSPanel, closing === panel else { return }
        panel = nil
    }
}

@MainActor
private struct PermissionHelper: View {
    let permission: SetupPermission
    @ObservedObject private var assistant = PermissionAssistant.shared
    @State private var requested = false
    @State private var checked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("隐私与安全性 → \(permission.destination)")
                .font(.headline)
            ApplicationDragSource()
            Text("把上方应用拖到右侧列表，打开同名开关。已有这项时，直接打开开关即可。")
            Text("拖不进去？点列表中的「＋」添加，或点下方「请求权限」后按系统提示操作。")
                .foregroundStyle(.secondary)
            HStack {
                Button("在访达中显示") { ApplicationBundleLink.reveal() }
                    .disabled(ApplicationBundleLink.current == nil)
                Spacer()
                Button("打开设置") { permission.openSettings() }
            }
            Divider()
            if assistant.allowed.contains(permission) {
                Label("已授权，可以关闭此窗口。", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if checked || requested {
                Text("暂未检测到权限。请核对应用路径。若系统要求重启，请退出并重新打开这个版本。")
                    .foregroundStyle(.secondary)
            } else {
                Text("仅在 macOS 系统窗口中确认身份。").foregroundStyle(.secondary)
            }
            HStack {
                if !assistant.allowed.contains(permission) {
                    Button("请求权限") {
                        requested = true
                        permission.request()
                        assistant.recheck()
                    }
                }
                Spacer()
                Button("重新检查") {
                    checked = true
                    assistant.recheck()
                }
                Button("关闭") { assistant.dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.small)
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(width: 312, alignment: .topLeading)
    }
}

@MainActor
struct PermissionGuide: View {
    @ObservedObject private var assistant = PermissionAssistant.shared
    @State private var checked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(SetupPermission.allCases, id: \.self) { permission in
                let granted = assistant.allowed.contains(permission)
                HStack(spacing: 10) {
                    Image(systemName: permission.icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(permission.title).font(.headline)
                        Text(permission.usage).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    STStatusBadge(text: granted ? "已授权" : "未授权", tone: granted ? .success : .neutral)
                    Button("打开\(permission.title)设置") { assistant.open(permission) }
                        .buttonStyle(.bordered)
                }
            }
            Divider()
            Text("1. 点上方对应按钮，在「隐私与安全性」中找到权限列表。")
            ApplicationDragSource()
            Text("2. 将虚线框里的应用拖入列表，打开开关。列表已有此应用时，直接打开开关。")
            Text("3. 按系统提示确认身份。回到这里会自动检查，也可以手动重新检查。")
            HStack {
                Button("在访达中显示") { ApplicationBundleLink.reveal() }
                    .buttonStyle(.link)
                    .disabled(ApplicationBundleLink.current == nil)
                Spacer()
                Button("重新检查") {
                    checked = true
                    assistant.recheck()
                }
                .buttonStyle(.bordered)
            }
            Text(checked
                 ? "状态已刷新。若已打开开关但仍显示未授权，请核对应用路径，退出后重新打开当前版本。"
                 : "设置窗口挡住图标时，从置顶小窗拖动。若系统不接受拖放，可点「＋」添加，或从小窗请求权限。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { assistant.refresh() }
    }
}
