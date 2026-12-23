import SwiftUI
import Foundation

enum LocalOllama {
    private struct Tags: Decodable {
        struct Model: Decodable {
            let name: String
            let remote_model: String?
            let remote_host: String?
        }
        let models: [Model]
    }

    // A local service must not be able to redirect discovery off this Mac.
    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }

    static func models() async throws -> [String] {
        guard let url = URL(string: "http://127.0.0.1:11434/api/tags") else { throw ProviderError.invalidURL }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
        let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirect())
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try modelNames(from: data)
    }

    static func modelNames(from data: Data) throws -> [String] {
        let tags = try JSONDecoder().decode(Tags.self, from: data)
        var seen = Set<String>()
        return tags.models.compactMap { model in
            let name = model.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = name.lowercased()
            guard !name.isEmpty, model.remote_model?.isEmpty != false, model.remote_host?.isEmpty != false,
                  !lower.hasSuffix(":cloud"), !lower.hasSuffix("-cloud"), seen.insert(name).inserted else { return nil }
            return name
        }
    }

    static func preferred(in models: [String], current: String) -> String? {
        if models.contains(current) { return current }
        return models.first { $0.localizedCaseInsensitiveContains("qwen") } ?? models.first
    }

    static func configured(_ original: AppSettings, model: String) -> AppSettings {
        var settings = original
        settings.apiBaseURL = "http://127.0.0.1:11434/v1"
        settings.model = model
        settings.providerName = "Ollama"
        return settings
    }
}

extension SettingsView {
    // MARK: - Translation

    var translationTab: some View {
        Form {
            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(ProviderPreset.all) { preset in
                        providerCard(preset)
                    }
                }
                Text("点击其他服务会填入它的默认地址和模型；再次点击当前服务不会覆盖你已经修改的内容。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                STSectionHeader(title: "常用服务", systemImage: "square.stack.3d.up")
            }

            Section {
                fieldRow("API 地址") {
                    TextField("https://api.example.com/v1", text: $store.settings.apiBaseURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 300)
                }

                fieldRow("模型") {
                    TextField("model-name", text: $store.settings.model)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 300)
                }

                fieldRow("API Key") {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Group {
                                if showKey {
                                    TextField("本地模型可留空", text: $apiKey)
                                } else {
                                    SecureField("本地模型可留空", text: $apiKey)
                                }
                            }
                            .textFieldStyle(.roundedBorder)

                            Button {
                                showKey.toggle()
                            } label: {
                                Image(systemName: showKey ? "eye.slash" : "eye")
                                    .frame(width: 18)
                            }
                            .buttonStyle(.borderless)
                            .help(showKey ? "隐藏 API Key" : "显示 API Key")
                        }
                        .frame(width: 300)

                        if let apiKeyError {
                            Text(apiKeyError)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: 300, alignment: .leading)
                        } else if let apiKeySavedNote {
                            Label(apiKeySavedNote, systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 300, alignment: .leading)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Button(isTesting ? "测试中…" : "测试连接") {
                        testConnection()
                    }
                    .buttonStyle(.bordered)
                    .disabled(isTesting)

                    if let health {
                        STStatusBadge(
                            text: health.ok ? "连接正常" : "连接失败",
                            tone: health.ok ? .success : .danger
                        )
                    }

                    Spacer()
                }

                if let health {
                    Text(health.message)
                        .font(.caption)
                        .foregroundStyle(health.ok ? Color.secondary : Color.red)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("地址填到 /v1 即可；本地模型可留空 API Key，Key 存在系统钥匙串。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                STSectionHeader(title: "模型服务", systemImage: "network")
            }

            Section {
                HStack {
                    if ollamaModels.isEmpty {
                        STStatusBadge(text: "未检测到 Ollama", tone: .neutral)
                        Text("先确认本地服务正在运行")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        STStatusBadge(text: "发现 \(ollamaModels.count) 个模型", tone: .success)
                        Text(ollamaModels.prefix(3).joined(separator: "、"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                HStack {
                    Button("使用本地 Ollama") {
                        let model = LocalOllama.preferred(in: ollamaModels, current: store.settings.model) ?? "qwen2.5:3b"
                        store.settings = LocalOllama.configured(store.settings, model: model)
                    }
                    .buttonStyle(.bordered)

                    Button("重新检测") { refreshOllama() }
                        .buttonStyle(.bordered)
                }
            } header: {
                STSectionHeader(title: "本地 Ollama", systemImage: "desktopcomputer")
            }

            Section {
                Text("引擎顺序：单词查内置词库 → 缓存 → 本地/在线模型 → macOS 系统翻译 → 原文复制。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("目标语言", selection: $store.settings.targetLanguage) {
                    ForEach(LanguageCatalog.targets) { language in
                        Text(language.displayName).tag(language.displayName)
                    }
                }

                Stepper(
                    "上下文长度：\(store.settings.contextLength) 字符",
                    value: $store.settings.contextLength,
                    in: 0...3000,
                    step: 200
                )

                Toggle("AX 取不到时用剪贴板降级", isOn: $store.settings.useClipboardFallback)
                Toggle("显示朗读按钮", isOn: $store.settings.enableTTS)
                Toggle("允许截图 OCR", isOn: $store.settings.enableOCR)
                Toggle("使用 macOS 系统词典（推荐）", isOn: $store.settings.useAppleDictionary)
                Toggle("鼠标划词后显示查询图标", isOn: $store.settings.enableMouseSelection)
                Toggle("鼠标悬停图标自动翻译", isOn: $store.settings.mouseHoverTranslate)
                    .disabled(!store.settings.enableMouseSelection)
                Toggle("按住 Control 悬停取词", isOn: $store.settings.enableHoverWordCapture)

                Text("悬停取词：按住 Control 并把鼠标停在一个单词上约 0.45 秒，词旁会出现查询图标；它不会改变选区或剪贴板。Safari、Chrome、TextEdit、Preview 已实测可用，部分 Electron/PDF 控件可能跳过。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("鼠标划词、连按两次 Control、悬停取词和悬停翻译需要辅助功能权限；关闭时仍然可以用快捷键划词。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                LabeledContent("温度") {
                    HStack(spacing: 8) {
                        Slider(value: $store.settings.temperature, in: 0...1, step: 0.1)
                            .frame(width: 180)
                        Text(String(format: "%.1f", store.settings.temperature))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .trailing)
                    }
                }

                LabeledContent("最大输出") {
                    Stepper(
                        "\(store.settings.maxOutputTokens) tokens",
                        value: $store.settings.maxOutputTokens,
                        in: 256...4_096,
                        step: 256
                    )
                }
            } header: {
                STSectionHeader(title: "翻译行为", systemImage: "slider.horizontal.3")
            }

            Section {
                Picker("译文风格", selection: $store.settings.translationStyle) {
                    ForEach(TranslationStyle.allCases, id: \.self) { style in
                        Text(style.title).tag(style)
                    }
                }

                AutoTranslateRow(store: store, writing: WritingSettings.shared)

                Toggle("连按两次 Control 翻译当前选区", isOn: $store.settings.enableDoubleControlTranslate)
                    .disabled(!store.settings.enableMouseSelection)

                Text("立即翻译会在每次划词后直接调用翻译链，适合高频阅读；不确定时保持关闭，先用浮标确认选区。连按两次 Control 则适合键盘操作，不必把鼠标移到浮标上，也不会自动触发。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                STSectionHeader(title: "阅读节奏", systemImage: "hare")
            }

            Section {
                Text("术语表会在提示词里要求模型优先采用指定译法；适合人名、产品名、论文术语。留空不生效。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach($store.settings.glossary) { $entry in
                    HStack(spacing: 8) {
                        TextField("原文术语", text: $entry.term)
                            .textFieldStyle(.roundedBorder)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        TextField("指定译法", text: $entry.translation)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            store.settings.glossary.removeAll { $0.id == entry.id }
                        } label: {
                            Image(systemName: "trash")
                                .frame(width: 18)
                        }
                        .buttonStyle(.borderless)
                        .help("删除这条术语")
                    }
                }

                HStack(spacing: 8) {
                    TextField("原文术语", text: $newGlossaryTerm)
                        .textFieldStyle(.roundedBorder)
                    TextField("指定译法", text: $newGlossaryTranslation)
                        .textFieldStyle(.roundedBorder)
                    Button("添加") {
                        let entry = GlossaryEntry(term: newGlossaryTerm, translation: newGlossaryTranslation)
                        guard entry.isValid else { return }
                        let term = entry.term.trimmingCharacters(in: .whitespacesAndNewlines)
                        if store.settings.glossary.count >= 64 {
                            glossaryMessage = "术语表最多 64 条；请先删除不用的条目。"
                            return
                        }
                        if store.settings.glossary.contains(where: {
                            $0.term.compare(term, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                        }) {
                            glossaryMessage = "术语“\(term)”已经存在，请直接编辑原条目。"
                            return
                        }
                        store.settings.glossary.append(entry)
                        newGlossaryTerm = ""
                        newGlossaryTranslation = ""
                        glossaryMessage = nil
                    }
                    .buttonStyle(.bordered)
                    .disabled(!GlossaryEntry(term: newGlossaryTerm, translation: newGlossaryTranslation).isValid)
                }

                if let glossaryMessage {
                    Text(glossaryMessage)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } header: {
                STSectionHeader(title: "术语表", systemImage: "character.book.closed")
            }
        }
        .stFormSurface()
    }

    private func providerCard(_ preset: ProviderPreset) -> some View {
        let isSelected = store.settings.providerName == preset.name

        return Button {
            // Clicking the already-selected card must not silently overwrite
            // a custom URL or model that the user just typed.
            guard !isSelected else { return }
            apply(preset)
        } label: {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: providerIcon(for: preset))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.045))
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.name)
                        .font(.system(size: 12, weight: .semibold))
                    Text(preset.note)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.45))
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .background {
                if stAppearance == .liquidGlass {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.ultraThinMaterial)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.10),
                                        Color.clear,
                                        isSelected
                                            ? Color.accentColor.opacity(0.08)
                                            : Color.clear
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? Color.accentColor.opacity(0.08) : Color.primary.opacity(0.035))
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        stAppearance == .liquidGlass
                            ? (isSelected ? Color.accentColor.opacity(0.38) : Color.white.opacity(0.12))
                            : (isSelected ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.06)),
                        lineWidth: isSelected ? 1 : 0.8
                    )
            }
            .shadow(
                color: stAppearance == .liquidGlass ? Color.black.opacity(0.10) : .clear,
                radius: stAppearance == .liquidGlass ? 7 : 0,
                y: stAppearance == .liquidGlass ? 3 : 0
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func providerIcon(for preset: ProviderPreset) -> String {
        switch preset.id {
        case "deepseek": return "sparkles"
        case "openai": return "wand.and.stars"
        case "ollama": return "desktopcomputer"
        case "lmstudio": return "square.stack.3d.up"
        default: return "network"
        }
    }

    private func apply(_ preset: ProviderPreset) {
        store.settings.providerName = preset.name
        store.settings.apiBaseURL = preset.baseURL
        store.settings.model = preset.model
        health = nil
    }

    private func testConnection() {
        isTesting = true
        health = nil
        Task {
            let result = await ProviderHealth.check(
                baseURL: store.settings.apiBaseURL,
                apiKey: apiKey,
                model: store.settings.model
            )
            await MainActor.run {
                health = result
                isTesting = false
            }
        }
    }

    func refreshOllama() {
        Task { @MainActor in
            ollamaModels = (try? await LocalOllama.models()) ?? []
        }
    }
}


private struct AutoTranslateRow: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var writing: WritingSettings

    var body: some View {
        let actionBarActive = writing.options.menuEnabled && store.settings.enableMouseSelection
        VStack(alignment: .leading, spacing: 4) {
            Toggle("选中后立即翻译（跳过浮标）", isOn: $store.settings.autoTranslateOnSelection)
                .disabled(!store.settings.enableMouseSelection || actionBarActive)
            if actionBarActive {
                Text("已开启「划词后显示操作栏」：划词会先显示操作栏，立即翻译暂不生效。可在「AI 助手」关闭操作栏。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
