import Foundation
import XCTest
@testable import SelectionTranslator

final class CodexDraftTests: XCTestCase {
    func testGroupMembershipAndLegacyOptions() throws {
        let old = #"{"menuEnabled":true,"tabEnabled":false,"allowedAppID":"","actions":[{"id":"076ACA33-B111-4000-9E9E-694DE6BE8D87","title":"扩写","instruction":"写清步骤"}]}"#
        let options = try JSONDecoder().decode(WritingOptions.self, from: Data(old.utf8))
        XCTAssertEqual(options.menu.first, .codex)
        XCTAssertEqual(options.menu.filter { $0.group == .custom }.map(\.title), ["扩写"])
        XCTAssertEqual(options.menu.filter { $0.group == .reading }, [.term, .paper])
        XCTAssertEqual(options.menu.filter { $0.group == .writing }, [.polish, .rewrite])
        XCTAssertEqual(options.menu.filter { $0.group == .coding }, [.codex, .optimize, .requirements, .acceptance])
        XCTAssertTrue(options.menu.allSatisfy(\.isValid))
        XCTAssertEqual(Set(options.menu.map(\.id)).count, options.menu.count)
    }

    func testReadingAndWritingDoNotReceiveProjectMetadata() throws {
        for action in WritingAction.builtIns {
            let messages = try WritingEngine.messages(action: action, text: "示例", project: "PROJECT_TAG")
            XCTAssertEqual(try XCTUnwrap(messages[1]["content"]).contains("PROJECT_TAG"), action.group == .coding)
        }
    }

    func testSetupExampleChecksTheActualLoadingAndDoubleSubmitBehavior() throws {
        let draft = try CodexDraft(request: CodexDraft.setupExample, project: nil)
        let checks = draft.local.checks.joined()
        for phrase in ["连续点击", "只发出一次登录请求", "显示加载状态", "超时", "重试一次"] {
            XCTAssertTrue(checks.contains(phrase), phrase)
        }
        let unrelated = try CodexDraft(request: "调整登录页配色", project: nil)
        XCTAssertFalse(unrelated.render().contains("连续点击"))
        let analysis = try CodexDraft(request: "只分析如何防止重复提交登录表单", project: nil)
        XCTAssertTrue(analysis.readOnly)
        XCTAssertFalse(analysis.render().contains("连续点击"))
    }

    func testVagueSelectionRequestIncludesRelevantLocalFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try "import SwiftUI\n// hidden implementation".write(
            to: root.appendingPathComponent("SelectionIconController.swift"), atomically: true, encoding: .utf8
        )
        try "".write(to: root.appendingPathComponent("HistoryStore.swift"), atomically: true, encoding: .utf8)
        let project = try ProjectContext.scan(root)
        let input = "划词菜单挡住原文了，帮我改一下"
        let draft = try CodexDraft(request: input, project: project)
        let task = draft.render()
        for term in [input, "验收条件", "选区", "翻译", "不遮挡原文", "右下角", "SwiftUI", "SelectionIconController.swift"] {
            XCTAssertTrue(task.contains(term), term)
        }
        for privateText in ["hidden implementation", root.path, "HistoryStore.swift"] {
            XCTAssertFalse(task.contains(privateText), privateText)
        }
    }

    func testReadOnlyOverridesBugReportAndGeneratedInstructions() throws {
        for input in ["只分析登录失败的原因，不要改代码", "先别改，找一下搜索框的 bug", "Review only, fix later"] {
            let draft = try CodexDraft(request: input, project: nil)
            XCTAssertTrue(draft.readOnly)
            let task = draft.render(.init(steps: ["UNSAFE_STEP"], checks: ["CHECK"]))
            XCTAssertTrue(task.contains("严格只读"))
            XCTAssertFalse(task.contains("UNSAFE_STEP"))
        }
    }

    func testScopedRestrictionDoesNotTurnAChangeIntoAReadOnlyReview() throws {
        let scoped = try CodexDraft(request: "调整划词操作栏，但不要修改原来的翻译功能。", project: nil)
        XCTAssertFalse(scoped.readOnly)
        XCTAssertTrue(scoped.render().contains("不要修改原来的翻译功能"))
        for request in ["看看怎么调，不要修改。", "禁止改动任何文件", "请找一下原因，先别改代码"] {
            XCTAssertTrue(try CodexDraft(request: request, project: nil).readOnly, request)
        }
    }

    func testActionableBranchesAndNoInventedProject() throws {
        for (input, expected) in [("把搜索改好", "无匹配"), ("优化登录", "凭据"), ("自动补全有 bug", "原按键"),
                                  ("优化一下这个页面", "待确认"), ("提高性能", "实际耗时")] {
            let task = try CodexDraft(request: input, project: nil).render()
            XCTAssertTrue(task.contains(expected), input)
            XCTAssertFalse(task.contains("项目线索"))
            XCTAssertTrue(task.contains("- [ ]"))
        }
        XCTAssertThrowsError(try CodexDraft(request: "  \n", project: nil))
        XCTAssertThrowsError(try CodexDraft(request: String(repeating: "x", count: 8_001), project: nil))
    }

    func testAcceptsBoundedPlanOnlyAndAlwaysPreservesOriginalRequest() throws {
        let plan = try CodexDraft.Plan.parse(#"{"steps":["检查控件"],"checks":["点击一次，只显示一个浮窗"],"questions":[]}"#)
        let task = try CodexDraft(request: "划词菜单只改样式", project: nil).render(plan)
        XCTAssertTrue(task.contains("划词菜单只改样式"))
        XCTAssertTrue(task.contains("点击一次，只显示一个浮窗"))
        for bad in ["", "一段普通回复", #"{"steps":[],"checks":["a"],"questions":[]}"#,
                    #"{"steps":["a"],"checks":["\n"],"questions":[]}"#] {
            XCTAssertThrowsError(try CodexDraft.Plan.parse(bad))
        }
    }

    @MainActor
    func testStaleDraftDisablesExportAndAccountResetClearsContent() throws {
        let editor = CodexTaskEditor()
        editor.request = "划词操作栏"
        editor.generate(project: nil)
        XCTAssertTrue(editor.current)
        editor.request = "搜索无结果"
        XCTAssertFalse(editor.current)
        editor.generate(project: nil)
        editor.output += "补充手改"
        editor.projectChanged()
        XCTAssertTrue(editor.output.contains("补充手改"))
        XCTAssertFalse(editor.current)
        editor.reset()
        XCTAssertTrue(editor.request.isEmpty)
        XCTAssertTrue(editor.output.isEmpty)
    }
}
