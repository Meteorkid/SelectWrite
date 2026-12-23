import AppKit
import SwiftUI

enum SetupPermission: CaseIterable {
    case accessibility, screenRecording

    var title: String { self == .accessibility ? "辅助功能" : "屏幕录制" }
    var settingsTitle: String {
        switch self {
        case .accessibility: return PermissionGrantPolicy.accessibilitySettingsName(for: PermissionGrantPolicy.current)
        case .screenRecording: return "屏幕录制"
        }
    }
    var icon: String { self == .accessibility ? "accessibility" : "viewfinder" }
    var usage: String {
        self == .accessibility ? "读取选区、原位替换和 Tab 补全" : "仅截图识字（OCR）需要，可跳过"
    }

    var destination: String {
        switch self {
        case .accessibility:
            return PermissionGrantPolicy.current == .plusButtonOnly
                ? "系统与 App 保护覆盖"
                : "辅助功能（部分系统称「设备控制和数据访问」）"
        case .screenRecording:
            return "屏幕录制或「屏幕与系统音频录制」"
        }
    }

    var granted: Bool {
        switch self {
        case .accessibility: return Permissions.isAccessibilityTrusted(prompt: false)
        case .screenRecording: return Permissions.hasScreenRecordingPermission()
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
    static let shared = PermissionAssistant(
        readPermissions: { Set(SetupPermission.allCases.filter(\.granted)) },
        applyChanges: { AppState.shared?.applyPermissionChanges() }
    )
    @Published private(set) var allowed: Set<SetupPermission>
    @Published private(set) var isChecking = false
    private let readPermissions: () -> Set<SetupPermission>
    private let applyChanges: () -> Void
    private var pendingChecks: Task<Void, Never>?
    private var placementTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var panel: NSPanel?

    init(readPermissions: @escaping () -> Set<SetupPermission>, applyChanges: @escaping () -> Void) {
        self.readPermissions = readPermissions
        self.applyChanges = applyChanges
        allowed = readPermissions()
        super.init()

        // System Settings posts this when the Accessibility list changes, so
        // the helper can turn green without waiting for the next poll tick.
        observers.append(
            DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name("com.apple.accessibility.api"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refresh(reapplyMonitors: true)
                }
            }
        )

        // Once System Settings finishes opening, move the helper next to its
        // window and refresh permissions immediately.
        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == "com.apple.systempreferences" else { return }
                Task { @MainActor in
                    guard let self else { return }
                    self.refresh()
                    if self.panel?.isVisible == true { self.repositionPanel() }
                }
            }
        )
    }

    func refresh(reapplyMonitors: Bool = false) {
        let current = readPermissions()
        let trustChanged = current.contains(.accessibility) != allowed.contains(.accessibility)
        if current != allowed { allowed = current }
        if trustChanged || reapplyMonitors { applyChanges() }
    }

    func recheck() {
        pendingChecks?.cancel()
        refresh(reapplyMonitors: true)
        isChecking = true
        // 授权弹窗异步返回。置顶窗不会激活应用，在它显示期间继续短时检查。
        pendingChecks = Task { [weak self] in
            for attempt in 1...60 {
                let delay: Duration = attempt == 1 ? .milliseconds(350) : .seconds(1)
                do { try await Task.sleep(for: delay) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.refresh()
                if attempt >= 2 && self.panel?.isVisible != true {
                    self.isChecking = false
                    return
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.isChecking = false
        }
    }

    func openSettings(for permission: SetupPermission) {
        switch permission {
        case .accessibility: Permissions.openAccessibilitySettings()
        case .screenRecording: Permissions.openScreenRecordingSettings()
        }
        recheck()
        schedulePanelPlacement()
    }

    func open(_ permission: SetupPermission) {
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
        window.title = "\(AppVersion.englishName) · \(permission.settingsTitle)"
        window.contentView = root
        window.delegate = self
        panel = window

        // Start at the top-right corner of the current display, then follow
        // System Settings once its window has appeared.
        if let visible = (NSApp.keyWindow?.screen ?? NSScreen.main)?.visibleFrame {
            let origin = PermissionPanelPlacement.origin(
                panelSize: window.frame.size,
                settingsFrame: nil,
                visibleFrame: visible
            )
            window.setFrameOrigin(origin)
        }
        window.orderFrontRegardless()
        openSettings(for: permission)
    }

    func dismiss() { panel?.close() }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSPanel, closing === panel else { return }
        placementTask?.cancel()
        placementTask = nil
        panel = nil
    }

    private func schedulePanelPlacement() {
        placementTask?.cancel()
        placementTask = Task { [weak self] in
            for delay in [180, 450, 900, 1_600] as [UInt64] {
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.repositionPanel()
            }
        }
    }

    private func repositionPanel() {
        guard let panel, panel.isVisible else { return }
        let settingsFrame = systemSettingsWindowFrame()
        let screen: NSScreen?
        if let settingsFrame {
            let center = CGPoint(x: settingsFrame.midX, y: settingsFrame.midY)
            screen = NSScreen.screens.first { $0.frame.contains(center) }
        } else {
            screen = panel.screen ?? NSScreen.main
        }
        guard let visible = screen?.visibleFrame else { return }
        let origin = PermissionPanelPlacement.origin(
            panelSize: panel.frame.size,
            settingsFrame: settingsFrame,
            visibleFrame: visible
        )
        if panel.frame.origin != origin {
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
    }

    /// Bounds of System Settings' main window in Cocoa coordinates, without
    /// requiring Screen Recording access. Returns nil before the window opens.
    private func systemSettingsWindowFrame() -> CGRect? {
        guard let settingsApp = NSWorkspace.shared.runningApplications.first(
            where: { $0.bundleIdentifier == "com.apple.systempreferences" }
        ) else { return nil }
        let pid = settingsApp.processIdentifier
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        for window in windows {
            guard let owner = window[kCGWindowOwnerPID as String] as? NSNumber,
                  owner.int32Value == pid else { continue }
            guard let layer = window[kCGWindowLayer as String] as? NSNumber,
                  layer.intValue == 0 else { continue }
            guard let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.width >= 300, rect.height >= 240 else { continue }
            return PermissionPanelPlacement.cocoaRect(
                fromQuartz: rect,
                primaryScreenHeight: primaryHeight
            )
        }
        return nil
    }
}

@MainActor
private struct PermissionHelper: View {
    let permission: SetupPermission
    @ObservedObject private var assistant = PermissionAssistant.shared
    @State private var requested = false
    @State private var checked = false

    private let plusOnly = PermissionGrantPolicy.current == .plusButtonOnly

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: permission.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("隐私与安全性 → \(permission.destination)")
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(
                plusOnly
                    ? "点列表左下角的「＋」，选择下面这份应用；按系统提示确认并允许，有开关时再打开它。"
                    : "按住下面的应用图标，拖进右侧列表，再打开同名开关。列表已有此应用时，直接打开开关。"
            )
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if plusOnly {
                ApplicationPickerHintCard()
            } else {
                ApplicationDragSource()
            }
            status
            HStack {
                Button("在访达中显示") { ApplicationBundleLink.reveal() }
                    .disabled(ApplicationBundleLink.current == nil)
                Button("打开设置") { assistant.openSettings(for: permission) }
                Spacer()
                if !plusOnly && !assistant.allowed.contains(permission) {
                    Button("请求权限") {
                        requested = true
                        permission.request()
                        assistant.recheck()
                    }
                }
                Button("重新检查") {
                    checked = true
                    assistant.recheck()
                }
            }
            Divider()
            HStack(alignment: .center) {
                Text(plusOnly ? "列表中看不到本应用时，点「＋」重新选择它。" : "拖不进去？点列表中的「＋」添加。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("关闭") { assistant.dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.small)
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(width: 336, alignment: .topLeading)
    }

    @ViewBuilder
    private var status: some View {
        if assistant.allowed.contains(permission) {
            VStack(alignment: .leading, spacing: 3) {
                Label("已授权，可以关闭此窗口。", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                if permission == .accessibility, plusOnly {
                    Text("若划词仍无反应，请在列表中确认已允许控制所有 App，或把要查词的 App 设为「随时允许」。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else if assistant.isChecking {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("正在等待系统更新授权状态…")
                    .foregroundStyle(.secondary)
            }
        } else if checked || requested {
            Text("暂未检测到权限。若已在列表里确认，请确认选中的是这份应用，再退出并重新打开它。")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("仅在 macOS 系统窗口中确认身份。")
                .foregroundStyle(.secondary)
        }
    }
}

@MainActor
struct PermissionGuide: View {
    @ObservedObject private var assistant = PermissionAssistant.shared
    @State private var checked = false
    private let plusOnly = PermissionGrantPolicy.current == .plusButtonOnly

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
                        Text(permission.settingsTitle).font(.headline)
                        Text(permission.usage).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    STStatusBadge(text: granted ? "已授权" : "未授权", tone: granted ? .success : .neutral)
                    Button("打开设置") { assistant.open(permission) }
                        .buttonStyle(.bordered)
                }
            }
            Divider()
            Text("1. 点右侧「打开设置」，在「隐私与安全性」找到对应列表。")
            if plusOnly {
                ApplicationPickerHintCard()
                Text("2. 点列表左下角「＋」，选择这份应用并按系统提示确认；列表已有它时，直接打开开关或允许。")
            } else {
                ApplicationDragSource()
                Text("2. 按住应用图标，拖进权限列表，打开同名开关。列表已有此应用时，直接打开开关。")
            }
            Text("3. 按系统提示确认身份。回到这里会自动复查，也可以手动重新检查。")
            HStack {
                Button("在访达中显示") { ApplicationBundleLink.reveal() }
                    .buttonStyle(.link)
                    .disabled(ApplicationBundleLink.current == nil)
                Spacer()
                if assistant.isChecking {
                    ProgressView().controlSize(.mini)
                }
                Button("重新检查") {
                    checked = true
                    assistant.recheck()
                }
                .buttonStyle(.bordered)
            }
            Text(checkHint)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { assistant.refresh() }
    }

    private var checkHint: String {
        guard checked else {
            if plusOnly {
                return "macOS 27.3 起权限列表改为用「＋」选择应用，不再接受拖入。点「打开设置」会弹出置顶小窗，小窗始终在系统设置上方，可照着提示操作。"
            }
            return "点「打开…设置」会弹出置顶小窗，小窗始终在系统设置上方，可直接拖动图标。若系统不接受拖放，可点「＋」添加，或在小窗里请求权限。"
        }
        if assistant.allowed.count == SetupPermission.allCases.count {
            if plusOnly {
                return "当前应用的两项权限均已生效。若划词仍无反应，请在「系统与 App 保护覆盖」里确认允许控制所有 App，或把目标 App 设为「随时允许」。"
            }
            return "当前应用的两项权限均已生效。"
        }
        return "若列表里已有旧版同名应用，请先用「＋」选择上方这份应用，避免选到旧版。屏幕录制可能需要退出并重新打开应用。"
    }
}
