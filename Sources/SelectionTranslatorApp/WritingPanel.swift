import AppKit
import SwiftUI

/// Keeping this window non-key is essential. "替换选区" must not focus a
/// different editor before ExternalText has checked the original selection.
@MainActor
final class WritingPanel: ObservableObject {
    @Published private(set) var result = ""
    @Published private(set) var notice = ""
    @Published private(set) var busy = false
    private var target: ExternalText?
    private var editAction: (() -> Void)?
    func edit() { editAction?() }
    private var panel: SelectionIconPanel?
    private var job: Task<Void, Never>?
    var isVisible: Bool { panel != nil }
    var canReplace: Bool { target != nil && !result.isEmpty }

    func show(
        action: WritingAction, capture: CaptureResult, original: ExternalText?, project: ProjectContext?,
        summary: String?, settings: AppSettings, onEdit: @escaping (String) -> Void
    ) {
        hide()
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        let detailed = action == .codex || action == .paper || action.group == .coding
        let size = CGSize(width: min(detailed ? 522 : 408, screen.visibleFrame.width - 20),
                          height: min(detailed ? 410 : 256, screen.visibleFrame.height - 20))
        let origin = PanelPlacement.origin(
            for: size, anchor: capture.selectionBounds, fallback: point, visibleFrame: screen.visibleFrame
        )
        let panel = SelectionIconPanel(
            contentRect: CGRect(origin: origin, size: size), styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered, defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.sharingType = .none
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let view = WritingResultView(
            model: self, title: action.title, source: capture.appName,
            usingProject: action == .codex ? project != nil : summary != nil,
            isCodex: action == .codex
        )
        panel.contentView = FirstMouseHostingView(rootView: view)
        self.panel = panel
        panel.orderFrontRegardless()

        // A delayed click on the action bar must not send an old selection.
        guard let bundle = capture.bundleID,
              !settings.isAppExcluded(bundle),
              let fresh = SelectionCaptureService.accessibilityCapture(maxContextLength: 0),
              fresh.bundleID == bundle, fresh.selectedText.utf16.elementsEqual(capture.selectedText.utf16)
        else { notice = "选区已变化，请重新划词。"; return }
        if let original {
            guard original.stillCurrent() else { notice = "焦点或原文已变化，请重新划词。"; return }
            if action.group != .reading { target = original }
        }

        let input = capture.selectedText
        if action == .codex {
            do {
                let draft = try CodexDraft(request: input, project: project)
                editAction = { onEdit(input) }
                result = draft.render()
                notice = target == nil ? "选区不可写，可复制任务。" :
                    (project == nil ? "本机生成 · 未选项目" : "本机生成 · \(draft.paths.count) 个候选文件")
            } catch {
                notice = error.localizedDescription
            }
            return
        }

        busy = true
        job = Task { [weak self] in
            do {
                let output = try await WritingEngine.generate(
                    action: action, text: input, project: summary, settings: settings
                )
                guard let self, !Task.isCancelled else { return }
                if action.group == .reading {
                    self.notice = "基于所选片段生成，请对照原文核实。"
                } else if self.target?.stillCurrent() != true {
                    self.target = nil
                    self.notice = "原选区只读或已变化，可复制结果。"
                }
                self.result = output
                self.busy = false
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.target = nil
                self.notice = error.localizedDescription
                self.busy = false
            }
        }
    }

    func replace() {
        guard let target, !result.isEmpty else { return }
        self.target = nil
        let replacement = result
        guard target.replace(with: replacement) else {
            notice = "无法确认原选区可写。请复制结果。"
            return
        }
        notice = "正在核对写入结果…"
        job = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            if target.confirms(replacement) { self.hide() }
            else { self.notice = "未能确认写入，请先核对原文，避免重复粘贴。" }
        }
    }

    func copy() {
        guard !result.isEmpty else { return }
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        if clipboard.setString(result, forType: .string) { hide() }
        else { notice = "复制失败，请重试。" }
    }

    func hide() {
        guard panel != nil else { return }
        job?.cancel()
        job = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel?.close()
        panel = nil
        target = nil
        editAction = nil
        result = ""
        notice = ""
        busy = false
    }
}

private struct WritingResultView: View {
    @ObservedObject var model: WritingPanel
    let title: String
    let source: String
    let usingProject: Bool
    let isCodex: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "wand.and.stars").foregroundStyle(Color.accentColor)
                Text(verbatim: title).font(.headline)
                Text(verbatim: source).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if usingProject { Image(systemName: "folder.fill").help("已附带项目摘要") }
                Button(action: model.hide) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).help("取消并关闭")
            }
            Divider()
            if model.busy {
                Spacer()
                ProgressView("正在生成…").controlSize(.small)
                Spacer()
            } else {
                ScrollView {
                    Text(verbatim: model.result.isEmpty ? model.notice : model.result)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
            HStack {
                if model.busy {
                    Spacer()
                    Button("取消", action: model.hide)
                } else if model.result.isEmpty {
                    Spacer()
                    Button("关闭", action: model.hide)
                } else {
                    Text(model.notice.isEmpty ? "请核对改写内容" : model.notice)
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if isCodex { Button("编辑…", action: model.edit) }
                    Button("复制", action: model.copy)
                    if model.canReplace {
                        Button("替换选区", action: model.replace).buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.primary.opacity(0.12)))
    }
}
