import SwiftUI

enum SetupStep: Int, CaseIterable {
    case permissions, model, practice

    var title: String {
        switch self {
        case .permissions: return "设置权限"
        case .model: return "选择 AI 模型"
        case .practice: return "试用划词和补全"
        }
    }
}

enum SetupCompletion {
    static let codex = "com.openai.codex"

    static func issue(settings: AppSettings, options: WritingOptions, trusted: Bool) -> String? {
        guard options.allowedAppID.isEmpty || options.allowedAppID == codex else {
            return "已为 \(options.allowedAppID) 配置补全。如要更换，请到「设置 → AI 助手」选择应用。"
        }
        guard trusted else { return "先回到第 1 步，打开「辅助功能」。" }
        guard WritingEngine.isLoopback(settings.apiBaseURL),
              !settings.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "请在第 2 步选择并验证本机模型。在线模型不能用于补全。"
        }
        guard !settings.isAppExcluded(codex) else {
            return "Codex 在排除列表中。如需使用，请到「设置 → 数据与权限」移除它。"
        }
        return nil
    }
}

@MainActor
struct OnboardingView: View {
    @ObservedObject var store: SettingsStore
    let onComplete: () -> Void
    let onOpenPrivacy: () -> Void
    @ObservedObject private var writing = WritingSettings.shared
    @ObservedObject private var assistant = PermissionAssistant.shared
    @State private var step = SetupStep.permissions

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch step {
                    case .permissions:
                        Text(store.settings.features.showCodingFeatures
                            ? "按需开启。仅生成 Codex 任务、输入翻译或剪贴板翻译，都可以直接下一步。"
                            : "按需开启。仅使用输入翻译或剪贴板翻译，也可以直接下一步。")
                            .font(.callout)
                        STPanelSurface {
                            PermissionGuide().padding(16)
                        }
                    case .model:
                        SetupModelStep(store: store)
                    case .practice:
                        practice
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 26)
                .padding(.vertical, 18)
            }
            .id(step)
            Divider()
            footer
        }
        .frame(width: 676, height: 622)
        .background(STWindowBackdrop(appearance: store.settings.appearance))
        .stAppearance(store.settings.appearance)
        .onChange(of: step) { _, _ in assistant.dismiss() }
    }

    private var header: some View {
        VStack(spacing: 16) {
            HStack(spacing: 13) {
                STBrandMark(size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Text(AppVersion.product).font(.system(size: 20, weight: .semibold))
                        Text(AppVersion.englishName)
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Text(AppVersion.mission).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Text("第 \(step.rawValue + 1) 步 / 共 3 步")
                    .monospacedDigit().font(.callout).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ForEach(SetupStep.allCases, id: \.self) { item in
                    let current = step == item
                    Button {
                        step = item
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "\(item.rawValue + 1).circle.fill")
                            Text(item.title)
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 33)
                        .foregroundStyle(current ? Color.accentColor : Color.secondary)
                        .background(current ? Color.accentColor.opacity(0.11) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(current ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 16)
        .background(STHeaderSurface())
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 12) {
            if store.settings.features.showCodingFeatures {
                STPanelSurface {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("先试一条 Codex 任务", systemImage: "terminal").font(.headline)
                            Spacer()
                            Button("打开示例任务") {
                                onComplete()
                                AppState.shared?.openCodexTask(CodexDraft.setupExample)
                            }
                            .buttonStyle(.bordered)
                        }
                        Text("示例会在本机生成。你可以选择项目、改写需求，按 ⌘↩ 重新生成。核对后复制给 Codex，应用不会自动发送。")
                    }
                    .padding(15)
                }
            }
            STPanelSurface {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("划词后显示操作栏", isOn: Binding(
                        get: { writing.options.menuEnabled && store.settings.enableMouseSelection },
                        set: { enabled in
                            if enabled { store.settings.enableMouseSelection = true }
                            writing.options.menuEnabled = enabled
                        }
                    ))
                    .font(.headline)
                    .disabled(!trusted && !writing.options.menuEnabled)
                    if !trusted {
                        Button("划词需辅助功能，返回第 1 步设置") { step = .permissions }.buttonStyle(.link)
                    }
                    Text(store.settings.features.showCodingFeatures
                        ? "开启后，拖选一段文字，点「翻译」或「编程 → 优化提示词」。AI 动作将选区发给当前模型。检查结果后点「替换选区」，不支持写入时改用复制。关闭操作栏可恢复原来的划词翻译方式。"
                        : "开启后，拖选一段文字，点「翻译」或操作栏里的 AI 动作。AI 动作将选区发给当前模型。检查结果后点「替换选区」，不支持写入时改用复制。关闭操作栏可恢复原来的划词翻译方式。")
                    if store.settings.features.showCodingFeatures {
                        Divider()
                        Toggle("仅在 Codex 启用 Tab 补全", isOn: codexToggle)
                            .font(.headline)
                            .disabled(completionIssue != nil && !codexToggle.wrappedValue)
                        if let completionIssue {
                            Text(completionIssue).foregroundStyle(.secondary)
                        }
                        Text("启用后，最多将光标前 400 个字符发给本机服务。在兼容输入框中输入至少 4 个字后停顿，看到候选再按提示用 Tab 或 ⌥Tab 接受，Esc 取消。")
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .padding(15)
            }
            Text("日后可从菜单栏的「配置向导」重新打开。模型和动作可在「设置」中调整。")
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var trusted: Bool { assistant.allowed.contains(.accessibility) }

    private var completionIssue: String? {
        SetupCompletion.issue(settings: store.settings, options: writing.options, trusted: trusted)
    }

    private var codexToggle: Binding<Bool> {
        Binding(
            get: { writing.options.tabEnabled && writing.options.allowedAppID == SetupCompletion.codex },
            set: { enabled in
                var options = writing.options
                if enabled {
                    guard completionIssue == nil else { return }
                    options.allowedAppID = SetupCompletion.codex
                } else if options.allowedAppID != SetupCompletion.codex { return }
                options.tabEnabled = enabled
                writing.options = options
            }
        )
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button("隐私说明", action: onOpenPrivacy).buttonStyle(.link)
            Spacer()
            if step != .practice {
                Button("稍后配置", action: onComplete).buttonStyle(.plain).foregroundStyle(.secondary)
            }
            if let previous = SetupStep(rawValue: step.rawValue - 1) {
                Button("上一步") { step = previous }
            }
            Button(step == .practice ? "完成" : "下一步") {
                if let next = SetupStep(rawValue: step.rawValue + 1) { step = next }
                else { onComplete() }
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
        .padding(.horizontal, 26)
        .padding(.vertical, 14)
        .background(STHeaderSurface())
    }
}
