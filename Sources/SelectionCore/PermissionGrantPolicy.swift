import Foundation

/// How macOS expects the user to add an app to a privacy list.
///
/// macOS 27.3 split "Device Control and Data Access" into "System & App
/// Protection Override" and "Accessibility", and changed the lists to pick
/// apps with the "+" button instead of accepting a dropped app. Older systems
/// still accept drag-and-drop, so guidance has to follow the running OS.
enum PermissionGrantStyle: Equatable {
    case dragOrPlus
    case plusButtonOnly
}

enum PermissionGrantPolicy {
    static func style(for version: OperatingSystemVersion) -> PermissionGrantStyle {
        if version.majorVersion > 27 { return .plusButtonOnly }
        if version.majorVersion == 27 && version.minorVersion >= 3 { return .plusButtonOnly }
        return .dragOrPlus
    }

    static var current: PermissionGrantStyle {
        style(for: ProcessInfo.processInfo.operatingSystemVersion)
    }

    static func accessibilitySettingsName(for style: PermissionGrantStyle) -> String {
        style == .plusButtonOnly ? "系统与 App 保护覆盖" : "辅助功能"
    }
}