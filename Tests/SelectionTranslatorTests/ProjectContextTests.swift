import XCTest
@testable import SelectionTranslator

final class ProjectContextTests: XCTestCase {
    private func temporaryProject() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func add(_ path: String, under root: URL, text: String = "") throws {
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    func testSummarizesStackAndScriptNamesWithoutCommandsOrCode() throws {
        let root = try temporaryProject()
        try add("package.json", under: root, text: """
        {"scripts":{"test:ui":"echo confidential", "api_key":"sensitive"},"dependencies":{"react":"^19"}}
        """)
        try add("src/task-list.tsx", under: root, text: "const confidential = 1")
        try add("backend/requirements.txt", under: root, text: "fastapi==0.120.0")
        try add("Sources/Views/Detail.swift", under: root, text: "import SwiftUI")
        let preview = try ProjectContext.scan(root)
        XCTAssertEqual(preview.name, root.lastPathComponent)
        for item in ["src/task-list.tsx", "test:ui", "React", "fastapi", "SwiftUI"] {
            XCTAssertTrue(preview.summary.contains(item), item)
        }
        for hidden in [root.path, "confidential", "api_key", "sensitive"] {
            XCTAssertFalse(preview.summary.contains(hidden), hidden)
        }
    }

    func testSkipsLinksAndSensitiveOrDeepPaths() throws {
        let root = try temporaryProject()
        let external = try temporaryProject()
        try add("main.py", under: root)
        try add("private.ts", under: external)
        try add("package.json", under: external, text: #"{"scripts":{"outside":"echo"}} "#)
        for path in ["node_modules/ui/raw.ts", ".git/cache.py", "secrets/blocked.py",
                     "credentials.swift", "a/b/c/d/hidden.py", "bad\nname.py"] {
            try add(path, under: root)
        }
        let link = root.appendingPathComponent("framework")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: external)
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("package.json"),
            withDestinationURL: external.appendingPathComponent("package.json")
        )
        let preview = try ProjectContext.scan(root)
        XCTAssertTrue(preview.summary.contains("main.py"))
        for hidden in ["raw.ts", "cache.py", "blocked.py", "credentials", "hidden.py", "name.py",
                       "private.ts", "outside", "package.json"] {
            XCTAssertFalse(preview.summary.contains(hidden), hidden)
        }
        XCTAssertThrowsError(try ProjectContext.scan(link))
    }

    func testEmptyProjectFailsAndLargeSummaryIsBounded() throws {
        let root = try temporaryProject()
        XCTAssertThrowsError(try ProjectContext.scan(root))
        try add("Sources/Project/EntryPointApp.swift", under: root)
        let component = String(repeating: "module-", count: 12)
        for i in 0..<30 {
            try add("\(component)/\(component)/file\(i).swift", under: root)
        }
        let summary = try ProjectContext.scan(root).summary
        XCTAssertTrue(summary.contains("EntryPointApp.swift"))
        XCTAssertLessThanOrEqual(summary.count, 1_200)
    }

    func testMatchesMacFeaturesWithoutMatchingTheEntireModuleOrEveryTab() throws {
        let root = try temporaryProject()
        let files = ["SelectionIconController", "MouseSelectionMonitor", "CompletionMonitor",
                     "SettingsShortcutsTab", "SettingsDataTab", "TranslationPipeline",
                     "HistoryStore", "HistorySearchBloom", "LaunchAtLoginController"]
        for file in files { try add("Sources/SelectionCore/\(file).swift", under: root) }
        let project = try ProjectContext.scan(root)
        let base = "Sources/SelectionCore/"
        XCTAssertEqual(project.relevantPaths(for: "划词后显示悬浮菜单").first, base + "SelectionIconController.swift")
        XCTAssertEqual(project.relevantPaths(for: "Fix the floating action bar"), [base + "SelectionIconController.swift"])
        XCTAssertEqual(project.relevantPaths(for: "按 Tab 自动补全"), [base + "CompletionMonitor.swift"])
        XCTAssertEqual(project.relevantPaths(for: "Tab 翻译"), [base + "TranslationPipeline.swift"])
        XCTAssertEqual(project.relevantPaths(for: "设置快捷键").first, base + "SettingsShortcutsTab.swift")
        XCTAssertEqual(project.relevantPaths(for: "搜索历史").first, base + "HistorySearchBloom.swift")
        XCTAssertTrue(project.relevantPaths(for: "前端搜索").isEmpty)
        XCTAssertTrue(project.relevantPaths(for: "登录").isEmpty)
    }

    func testDistinguishesMenuPlacementFromPreservedTranslationAndMissingCompletion() throws {
        let root = try temporaryProject()
        let request = "划词菜单会遮住原文，帮我调整一下，原来的翻译功能要保留。"
        let analysis = "只分析 Tab 自动补全偶尔失效的原因，不要改代码。"
        try add("Sources/TranslationPipeline.swift", under: root)
        let unrelated = try ProjectContext.scan(root)
        XCTAssertTrue(unrelated.relevantPaths(for: request).isEmpty)
        XCTAssertTrue(unrelated.relevantPaths(for: analysis).isEmpty)

        for file in ["SelectionIconController", "SelectionCaptureService", "MouseSelectionMonitor",
                     "PanelPlacement", "SelectionProbe", "CompletionMonitor"] {
            try add("Sources/\(file).swift", under: root)
        }
        try add("Tests/CompletionMonitorTests.swift", under: root)
        let project = try ProjectContext.scan(root)
        let paths = project.relevantPaths(for: request)
        XCTAssertEqual(paths.first, "Sources/SelectionIconController.swift")
        XCTAssertTrue(paths.contains("Sources/PanelPlacement.swift"))
        XCTAssertFalse(paths.contains("Sources/SelectionProbe.swift"))
        XCTAssertTrue(paths.allSatisfy { FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path) })
        XCTAssertEqual(project.relevantPaths(for: analysis), [
            "Sources/CompletionMonitor.swift", "Tests/CompletionMonitorTests.swift"
        ])
    }

    func testMatchesWebRoutesAndCodeIdentifiersInTheScannedSnapshotOnly() throws {
        let root = try temporaryProject()
        for path in ["src/components/SearchBar.tsx", "app/sign-in/page.tsx", "src/research.ts",
                     "src/UserProfile.vue", "server/search.py", "node_modules/search.ts",
                     ".cache/login.ts", "src/SearchToken.ts", "src/database.ts"] {
            try add(path, under: root)
        }
        let project = try ProjectContext.scan(root)
        try add("src/login.ts", under: root)
        XCTAssertEqual(project.relevantPaths(for: "给前端搜索加防抖"), ["src/components/SearchBar.tsx"])
        XCTAssertEqual(project.relevantPaths(for: "修复登录页面"), ["app/sign-in/page.tsx"])
        XCTAssertEqual(project.relevantPaths(for: "fix sign in"), ["app/sign-in/page.tsx"])
        XCTAssertEqual(project.relevantPaths(for: "update UserProfile"), ["src/UserProfile.vue"])
        XCTAssertTrue(project.relevantPaths(for: "add a table view").isEmpty)
        XCTAssertTrue(project.relevantPaths(for: "增加天气预报").isEmpty)
        XCTAssertTrue(ProjectContext(name: "Demo", summary: project.summary).relevantPaths(for: "search").isEmpty)
    }

    func testReturnsAtMostFourStableMatchesEvenOutsideTheSummary() throws {
        let root = try temporaryProject()
        for index in 0..<16 { try add("src/history-\(index).ts", under: root) }
        let project = try ProjectContext.scan(root)
        let results = project.relevantPaths(for: "历史记录")
        XCTAssertEqual(results.count, 4)
        XCTAssertEqual(results, project.relevantPaths(for: "history"))
        XCTAssertFalse(project.summary.contains("src/history-15.ts"))
        XCTAssertEqual(project.relevantPaths(for: "修复 src/history-15.ts").first, "src/history-15.ts")
    }
}
