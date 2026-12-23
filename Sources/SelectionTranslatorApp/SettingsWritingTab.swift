import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct SettingsWritingTab: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var writing: WritingSettings
    @ObservedObject private var assistant = PermissionAssistant.shared

    private var permissionHint: String {
        if PermissionGrantPolicy.current == .plusButtonOnly {
            return "划词、替换和补全需要系统权限。打开设置后，在列表左下角点「＋」选择本应用并确认。"
        }
        return "划词、替换和补全需要辅助功能。打开设置后，从置顶小窗拖入应用。"
    }

    var body: some View {
        Form {
            if !assistant.allowed.contains(.accessibility) {
                Section {
                    HStack {
                        Text(permissionHint)
                            .font(.callout)
                        Spacer()
                        Button("打开权限设置") { assistant.open(.accessibility) }
                    }
                }
            }
            Section {
                Toggle("阅读动作", isOn: $store.settings.features.showReadingActions)
                hint("划词操作栏中的「阅读」分组：术语解释、论文精读。")
                Toggle("写作动作", isOn: $store.settings.features.showWritingActions)
                hint("划词操作栏中的「写作」分组：润色、改写。")
                Toggle("编程与 Codex 任务", isOn: $store.settings.features.showCodingFeatures)
                hint("关闭后会隐藏菜单栏的「生成 Codex 任务…」、划词操作栏的「Codex 任务」和编程动作，并停用项目上下文与 Tab 补全。已保存的配置会保留，重新打开即可恢复。")
            } header: {
                STSectionHeader(title: "常用功能", systemImage: "switch.2")
            }

            Section {
                Toggle("划词后显示操作栏", isOn: Binding(
                    get: { writing.options.menuEnabled && store.settings.enableMouseSelection },
                    set: { enabled in
                        if enabled { store.settings.enableMouseSelection = true }
                        writing.options.menuEnabled = enabled
                    }
                ))
                hint("保留翻译和悬停查词。开启后，鼠标划词先显示操作栏，暂停划词自动翻译。")
                if store.settings.features.showCodingFeatures {
                    hint("「Codex 任务」先在本机生成，其他 AI 动作会将选中文字和指令发给当前模型（\(store.settings.model)）。")
                }
            } header: {
                STSectionHeader(title: "划词操作栏", systemImage: "text.cursor")
            }

            Section {
                if store.settings.features.showCodingFeatures {
                    HStack {
                        Text("一句话生成可编辑的开发任务。")
                        Spacer()
                        Button("打开 Codex 任务…") { AppState.shared?.openCodexTask() }
                    }
                }
                let groups = visibleBuiltInGroups
                if groups.isEmpty {
                    hint("内置动作已全部隐藏，可在上方「常用功能」中重新开启。")
                } else {
                    ForEach(groups, id: \.rawValue) { group in
                        LabeledContent(group.rawValue) {
                            Text(WritingAction.builtIns.filter { $0.group == group }.map(\.title).joined(separator: " · "))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                STSectionHeader(title: "内置动作", systemImage: "sparkles")
            }

            if store.settings.features.showCodingFeatures {
                projectSection
            }
            Section {
                ForEach($writing.options.actions) { $action in
                    actionEditor($action)
                }
                HStack {
                    Button("添加动作") {
                        writing.options.actions.append(WritingAction(title: "", instruction: ""))
                    }
                    .disabled(writing.options.actions.count >= 4)
                    Spacer()
                    hint("已添加 \(writing.options.actions.count) / 4 个，不占用内置动作。")
                }
                hint("自定义指令以明文保存在本机偏好设置中，请勿填写密钥或密码。")
            } header: {
                STSectionHeader(title: "自定义动作", systemImage: "wand.and.stars")
            }

            if store.settings.features.showCodingFeatures {
                completionSection
            }
        }
        .stFormSurface()
    }

    private var visibleBuiltInGroups: [WritingGroup] {
        [WritingGroup.reading, .writing, .coding].filter { store.settings.features.allows($0) }
    }

    private func actionEditor(_ action: Binding<WritingAction>) -> some View {
        let id = action.wrappedValue.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("名称（最多 10 字）", text: limited(action.title, to: 10))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                Spacer()
                hint("\(action.wrappedValue.instruction.count) / 1200 字")
                Button("删除", role: .destructive) {
                    writing.options.actions.removeAll { $0.id == id }
                }
                .controlSize(.small)
            }
            TextField("指令，例如保留原意，把选中的内容改写成简洁的邮件。", text: limited(action.instruction, to: 1200), axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...6)
        }
        .labelsHidden()
    }

    private var projectSection: some View {
        Section {
            HStack {
                if writing.scanning {
                    ProgressView().controlSize(.small)
                    Text("正在整理项目摘要…")
                } else {
                    Text(writing.project?.name ?? "尚未选择项目")
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Button("选择项目…") { writing.chooseProject() }
                if writing.project != nil {
                    Button("移除") { writing.clearProject() }
                }
            }
            .disabled(writing.scanning)
            if let error = writing.scanError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            if let project = writing.project {
                DisclosureGroup("预览将要发送的摘要") {
                    Text(verbatim: project.summary)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Toggle("向编程、自定义动作和 Tab 补全发送项目摘要", isOn: $writing.includeProject)
                .disabled(writing.project == nil || writing.scanning)
            hint("所选项目用于本机生成 Codex 任务。向模型发送摘要需单独开启。翻译、阅读和写作不附带摘要。")
        } header: {
            STSectionHeader(title: "项目上下文", systemImage: "folder")
        }
    }

    private var completionSection: some View {
        Section {
            HStack {
                TextField("允许的应用 Bundle ID", text: $writing.options.allowedAppID)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: writing.options.allowedAppID) { _, _ in
                        writing.options.tabEnabled = false
                    }
                Button("选择应用…") { chooseApp() }
            }
            Toggle("启用 Tab 补全", isOn: $writing.options.tabEnabled)
                .disabled(completionIssue != nil && !writing.options.tabEnabled)
            if let issue = completionIssue {
                Text(issue).font(.caption).foregroundStyle(.orange)
            }
            hint("行尾停输后出现建议。按 Tab 采纳，中文等输入法用 ⌥Tab，按 Esc 取消。只在所选应用的可写输入框中工作，需要辅助功能权限。")
            hint("每次最多把光标前 400 个字符发到本机服务。请确认该服务不会转发到云端。")
        } header: {
            STSectionHeader(title: "Tab 补全", systemImage: "keyboard")
        }
    }

    private var completionIssue: String? {
        guard WritingEngine.isLoopback(store.settings.apiBaseURL) else {
            return "补全仅支持本机回环服务，请在「翻译」中配置本机地址。"
        }
        let id = writing.options.allowedAppID
        guard !id.isEmpty, id.range(of: #"^[A-Za-z0-9.-]+$"#, options: .regularExpression) != nil else {
            return "请选择一个应用，或输入它的 Bundle ID。"
        }
        if id.lowercased() == Bundle.main.bundleIdentifier?.lowercased() {
            return "请选择本应用以外的输入目标。"
        }
        return nil
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = "选择允许补全的应用"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            guard let id = Bundle(url: url)?.bundleIdentifier, !id.isEmpty,
                  id.lowercased() != Bundle.main.bundleIdentifier?.lowercased() else {
                let alert = NSAlert()
                alert.messageText = "请选择其他应用"
                alert.informativeText = "目标应用需要有独立且可读取的 Bundle ID。"
                alert.runModal()
                return
            }
            writing.options.allowedAppID = id
        }
    }

    private func limited(_ binding: Binding<String>, to limit: Int) -> Binding<String> {
        Binding(get: { binding.wrappedValue }, set: { binding.wrappedValue = String($0.prefix(limit)) })
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
