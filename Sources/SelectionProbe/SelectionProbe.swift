import Foundation
import AppKit

@main
struct SelectionProbe {
    static func main() async {
        if let index = CommandLine.arguments.firstIndex(of: "--axat"),
           CommandLine.arguments.count > index + 2,
           let x = Double(CommandLine.arguments[index + 1]),
           let y = Double(CommandLine.arguments[index + 2]) {
            let system = AXUIElementCreateSystemWide()
            var element: AXUIElement?
            let result = AXUIElementCopyElementAtPosition(
                system,
                Float(x),
                Float(y),
                &element
            )
            guard result == .success, let element else {
                print("AXAT error=\(result.rawValue)")
                return
            }
            let role: String = AX.copy(element, kAXRoleAttribute) ?? "-"
            let title: String = AX.copy(element, kAXTitleAttribute) ?? "-"
            let description: String = AX.copy(element, kAXDescriptionAttribute) ?? "-"
            let value: String = AX.copy(element, kAXValueAttribute) ?? "-"
            var actions: CFArray?
            AXUIElementCopyActionNames(element, &actions)
            print("AXAT role=\(role) title=\(title) description=\(description) value=\(value)")
            print("AXAT actions=\(String(describing: actions))")
            if CommandLine.arguments.contains("--press") {
                let press = AXUIElementPerformAction(element, kAXPressAction as CFString)
                print("AXAT press=\(press.rawValue)")
            }
            return
        }

        if CommandLine.arguments.contains("--hover") {
            let monitor = await MainActor.run {
                let monitor = HoverWordMonitor()
                monitor.onWord = { capture, point in
                    print("HOVER app=\(capture.appName) bundle=\(capture.bundleID ?? "-") text=\(capture.selectedText)")
                    print("bounds=\(String(describing: capture.selectionBounds)) point=\(point)")
                    fflush(stdout)
                    exit(0)
                }
                monitor.start()
                return monitor
            }
            _ = monitor
            for _ in 0..<60 {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            print("HOVER timeout")
            return
        }

        let trusted = Permissions.isAccessibilityTrusted(prompt: false)
        print("Accessibility: \(trusted ? "granted" : "NOT granted")")
        guard trusted else {
            print("请给运行它的终端（Terminal / iTerm）授予「辅助功能」权限，然后重试。")
            return
        }

        let result = await MainActor.run {
            SelectionCaptureService.accessibilityCapture(maxContextLength: 1600)
        }
        var captured = result
        if captured == nil {
            captured = await MainActor.run {
                HoverWordCaptureService.capture(
                    at: NSEvent.mouseLocation,
                    maxContextLength: 1600
                )
            }
        }
        guard let result = captured else {
            print("没有取到选中文字或鼠标下的单词。先在 Safari / Preview / Word 里选中一段文字，或把鼠标停在一个英文单词上，再运行。")
            return
        }

        print("App: \(result.appName) [\(result.bundleID ?? "-")]")
        print("Window: \(result.windowTitle ?? "-")")
        print("Source: \(result.source.rawValue)")
        print("Selected (\(result.selectedText.count) chars):")
        print(result.selectedText)
        print("Context (\(result.context.count) chars):")
        print(result.context)

        if let data = try? JSONEncoder().encode(result) {
            let url = URL(fileURLWithPath: "/tmp/selection-probe.json")
            try? data.write(to: url)
            print("JSON: \(url.path)")
        }
    }
}
