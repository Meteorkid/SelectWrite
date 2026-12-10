import AppKit
import SwiftUI

@MainActor
final class CodexTaskWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let editor = CodexTaskEditor()

    func show(request: String?, store: SettingsStore, writing: WritingSettings) {
        if window == nil {
            let view = CodexTaskView(editor: editor, store: store, writing: writing)
            let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
                               styleMask: [.titled, .closable, .miniaturizable, .resizable],
                               backing: .buffered, defer: false)
            win.title = "\(AppVersion.product) · Codex 任务"
            win.contentMinSize = NSSize(width: 720, height: 480)
            win.isReleasedWhenClosed = false
            win.sharingType = .none
            win.delegate = self
            win.contentView = NSHostingView(rootView: view)
            win.center()
            window = win
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        guard let request, request != editor.request || !editor.current else { return }
        if editor.hasEdits {
            let alert = NSAlert()
            alert.messageText = "用新选区替换当前草稿？"
            alert.informativeText = "当前手动修改过的任务稿会被清空。"
            alert.addButton(withTitle: "载入新选区")
            alert.addButton(withTitle: "保留当前稿")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        editor.request = request
        editor.generate(project: writing.project)
    }

    func close() { window?.close() }

    func windowWillClose(_ notification: Notification) {
        editor.reset()
        window?.contentView = nil
        window = nil
    }
}

@MainActor
final class CodexTaskEditor: ObservableObject {
    @Published var request = "" {
        didSet { if oldValue != request { cancel(); message = "" } }
    }
    @Published var output = ""
    @Published private(set) var message = ""
    @Published private(set) var busy = false
    @Published private(set) var draft: CodexDraft?
    private var backup = ""
    private var job: Task<Void, Never>?

    var hasEdits: Bool { output != backup }
    var current: Bool { draft?.request == request.trimmingCharacters(in: .whitespacesAndNewlines) }
    var canGenerate: Bool {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        return !text.isEmpty && text.count <= 8_000 && !busy
    }

    func generate(project: ProjectContext?) {
        cancel()
        do {
            let next = try CodexDraft(request: request, project: project)
            draft = next
            show(next.render(), message: "本机生成 · 可直接编辑")
        } catch { message = error.localizedDescription }
    }

    func refine(settings: AppSettings, summary: String?, provider: OpenAICompatibleProvider = .init()) {
        guard current, let draft, !busy, !draft.readOnly else { return }
        busy = true
        message = "正在细化步骤与验收条件…"
        job = Task { [weak self] in
            do {
                let raw = try await WritingEngine.generate(
                    action: .codex, text: draft.request, project: summary, settings: settings, provider: provider
                )
                try Task.checkCancellation()
                let plan = try CodexDraft.Plan.parse(raw)
                self?.show(draft.render(plan), message: "AI 已细化 · 请核对范围和验收条件")
            } catch {
                guard !Task.isCancelled else { return }
                self?.message = error.localizedDescription
            }
            self?.busy = false
        }
    }

    func cancel() {
        job?.cancel()
        job = nil
        if busy { message = "已取消，保留原任务稿。" }
        busy = false
    }

    func reset() {
        cancel()
        request = ""
        draft = nil
        show("", message: "")
    }

    func projectChanged() {
        cancel()
        draft = nil
        if !hasEdits {
            show("", message: "")
        } else {
            message = "项目已更换，请核对保留的旧稿并重新生成。"
        }
    }

    func copy() {
        guard current, !output.isEmpty, !busy else { return }
        let board = NSPasteboard.general
        board.clearContents()
        message = board.setString(output, forType: .string) ? "已复制，可粘贴到 Codex。" : "复制失败，请重试。"
    }

    private func show(_ text: String, message: String) {
        backup = text
        output = text
        self.message = message
    }
}

@MainActor
private struct CodexTaskView: View {
    @ObservedObject var editor: CodexTaskEditor
    @ObservedObject var store: SettingsStore
    @ObservedObject var writing: WritingSettings
    @FocusState private var focused: Bool
    @State private var confirm: EditOperation?

    private enum EditOperation: String, Identifiable {
        case generate, refine
        var id: String { rawValue }
    }

    var body: some View {
        HStack(spacing: 0) {
            source.padding(18).frame(width: 300)
            Divider()
            result.padding(18)
        }
        .frame(minWidth: 720, minHeight: 480)
        .background(STWindowBackdrop(appearance: store.settings.appearance))
        .stAppearance(store.settings.appearance)
        .onAppear { focused = true }
        .onReceive(writing.$project.dropFirst()) { _ in editor.projectChanged() }
        .onChange(of: store.settings.model) { _, _ in editor.cancel() }
        .onChange(of: store.settings.apiBaseURL) { _, _ in editor.cancel() }
        .onChange(of: writing.includeProject) { _, _ in editor.cancel() }
        .alert(item: $confirm) { operation in
            Alert(title: Text("替换手动编辑的内容？"), message: Text("将从左侧的原始需求重新生成，当前编辑不会作为模型输入。"),
                  primaryButton: .default(Text("继续")) { perform(operation, force: true) },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("一句话需求", systemImage: "text.bubble").font(.headline)
            TextEditor(text: $editor.request)
                .focused($focused).font(.system(size: 14))
                .stEditorSurface(focused: focused)
                .frame(minHeight: 78, maxHeight: 160)
                .overlay(alignment: .topLeading) {
                    if editor.request.isEmpty {
                        Text("例如，划词菜单挡住原文了，帮我改一下。")
                            .foregroundStyle(.tertiary).padding(12).allowsHitTesting(false)
                    }
                }
            HStack {
                Text("\(editor.request.count) / 8000").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("本机生成  ⌘↩") { perform(.generate) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .disabled(!editor.canGenerate || writing.scanning)
            }
            Divider()
            HStack {
                Label("项目", systemImage: "folder").font(.headline)
                Spacer()
                Button("选择…") { writing.chooseProject() }.disabled(writing.scanning)
                if writing.project != nil { Button("移除") { writing.clearProject() } }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if writing.scanning { ProgressView("读取项目结构…").controlSize(.small) }
                    else if let error = writing.scanError { Text(error).foregroundStyle(.secondary) }
                    else if let project = writing.project {
                        Text(verbatim: project.name).fontWeight(.medium)
                        Text(verbatim: project.summary).font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("可选。选择目录后，任务稿会列出项目技术栈和可能相关的文件，供 Codex 核对。")
                            .foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minHeight: 42)
            Text("仅在本机整理。复制后由你决定是否发送给 Codex。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("任务稿", systemImage: "doc.text").font(.headline)
                Spacer()
                if let draft = editor.draft, editor.current, !draft.paths.isEmpty {
                    Text("已匹配 \(draft.paths.count) 个候选文件").font(.caption).foregroundStyle(.secondary)
                }
                Button("复制任务", action: editor.copy)
                    .disabled(!editor.current || editor.output.isEmpty || editor.busy)
            }
            TextEditor(text: $editor.output).font(.system(size: 13))
                .stEditorSurface()
                .disabled(editor.busy || editor.draft == nil && editor.output.isEmpty)
                .overlay(alignment: .topLeading) {
                    if editor.output.isEmpty && editor.draft == nil {
                        Text("在左侧写下目标，按 ⌘↩ 生成可编辑的步骤、验收条件和交付要求。")
                            .foregroundStyle(.secondary).padding(15).allowsHitTesting(false)
                    }
                }
            if !editor.current && !editor.output.isEmpty {
                Text("需求或项目已变化。右侧为旧稿，请重新生成。").font(.caption).foregroundStyle(.orange)
            } else if !editor.message.isEmpty {
                Text(verbatim: editor.message).lineLimit(3).font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Text("可选模型 · " + store.settings.model).lineLimit(1).truncationMode(.middle)
                Spacer()
                if editor.busy {
                    ProgressView().controlSize(.small)
                    Button("取消", action: editor.cancel)
                } else {
                    Button("AI 细化") { perform(.refine) }
                        .disabled(!editor.current || editor.draft?.readOnly == true || writing.scanning)
                }
            }
            Text(refineNote).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var refineNote: String {
        if editor.draft?.readOnly == true { return "检测到只读要求，已保留分析范围并关闭细化。" }
        return writing.summary == nil
            ? "细化会向当前模型发送原始需求和指令。当前未附带项目摘要。"
            : "已在「AI 助手」中允许发送摘要。细化会发送原始需求、指令和左侧项目摘要。"
    }

    private func perform(_ op: EditOperation, force: Bool = false) {
        if editor.hasEdits && !force { confirm = op; return }
        switch op {
        case .generate: editor.generate(project: writing.project)
        case .refine: editor.refine(settings: store.settings, summary: writing.summary)
        }
    }
}
