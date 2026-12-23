import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers

extension SettingsView {
    // MARK: - Document context & Anki

    var contextTab: some View {
        Form {
            Section {
                Text("把正在读的文章、论文或文档贴到这里。划词、剪贴板、输入翻译都会把这段内容作为背景交给模型；只会发送前 \(store.settings.documentContextMaxChars) 字符。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                TextEditor(text: $documentContext)
                    .font(.system(size: 13))
                    .stEditorSurface(focused: contextFocused)
                    .focused($contextFocused)
                    .frame(height: 160)
                    .disabled(!documentContextLoaded)
                    .overlay(alignment: .topLeading) {
                        if documentContext.isEmpty {
                            Text("粘贴正在读的文章、论文或文档…")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 13)
                                .allowsHitTesting(false)
                        }
                    }

                HStack(spacing: 8) {
                    Text("\(documentContext.count) / \(DocumentContextRepository.maxStoredCharacters) 字符")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)

                    if documentContextLoaded, !documentContext.isEmpty, let savedAt = documentContextSavedAt {
                        Label("已保存到本机", systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("保存时间：\(savedAt.formatted(date: .omitted, time: .standard))")
                    }

                    Spacer()

                    Button(isImportingPDF ? "导入中…" : "从 PDF 导入") {
                        importPDF()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isImportingPDF || !documentContextLoaded)

                    Button("从剪贴板填入") {
                        if let text = NSPasteboard.general.string(forType: .string) {
                            documentContext = String(text.prefix(DocumentContextRepository.maxStoredCharacters))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!documentContextLoaded)

                    Button("清空") {
                        clearContextAccountID = accountStore.activeID
                        showingClearContextConfirmation = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .alert("清空文档上下文？", isPresented: $showingClearContextConfirmation) {
                        Button("清空", role: .destructive) {
                            clearDocumentContext(accountID: clearContextAccountID ?? accountStore.activeID)
                        }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text(
                            documentContextLoaded
                                ? "这会删除当前账户已保存的加密文档上下文。"
                                : "当前文档上下文无法解密。清空会永久删除原文件，请确认钥匙串访问确实无法恢复。"
                        )
                    }

                    Button("立即保存") {
                        if DocumentContextRepository.write(documentContext, accountID: accountStore.activeID) {
                            documentContextError = nil
                            documentContextSavedAt = Date()
                        } else {
                            documentContextError = "保存失败：无法加密或写入文档上下文。原文件未被覆盖。"
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(!documentContextLoaded)
                }

                if let documentContextError {
                    Text(documentContextError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("编辑后约 0.4 秒自动加密保存；也可以点「立即保存」。切换账户或关闭设置时会先保存当前内容。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Toggle("翻译时使用这篇文档作为上下文", isOn: $store.settings.useDocumentContext)

                Stepper(
                    "本地文档最多发送：\(store.settings.documentContextMaxChars) 字符",
                    value: $store.settings.documentContextMaxChars,
                    in: 1000...12000,
                    step: 1000
                )

                Text("文档上下文只保存在本机，按账户隔离；上下文文件使用 AES-GCM 加密，只有主动翻译时才会把与选区相关的一段发送给你配置的服务。浏览器扩展还会附带最多 6,000 字符的当前页面文本。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let pdfImportMessage {
                    Text(pdfImportMessage)
                        .font(.caption)
                        .foregroundStyle(pdfImportMessage.hasPrefix("已导入") ? Color.secondary : Color.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                STSectionHeader(title: "整篇文章上下文", systemImage: "doc.text")
            }

            Section {
                Text("安装 Anki 与 AnkiConnect 插件（代码 2055492159），保持 Anki 运行，就能把收藏的单词/句子直接加到牌组。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                fieldRow("AnkiConnect 地址") {
                    TextField("http://127.0.0.1:8765", text: $store.settings.ankiURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 280)
                }

                fieldRow("牌组与笔记类型") {
                    HStack(spacing: 8) {
                        TextField("Default", text: $store.settings.ankiDeck)
                            .textFieldStyle(.roundedBorder)
                        TextField("Basic", text: $store.settings.ankiModel)
                            .textFieldStyle(.roundedBorder)
                    }
                    .frame(width: 280)
                }

                fieldRow("标签") {
                    TextField("SelectionTranslator", text: $store.settings.ankiTags)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 280)
                }

                HStack(spacing: 8) {
                    Button(isTestingAnki ? "测试中…" : "测试 AnkiConnect") {
                        testAnki()
                    }
                    .buttonStyle(.bordered)
                    .disabled(isTestingAnki)

                    Button(isExportingAnki ? "发送中…" : "发送收藏到 Anki") {
                        sendFavoritesToAnki()
                    }
                    .buttonStyle(.bordered)
                    .disabled(isExportingAnki)

                    if let ankiHealth {
                        STStatusBadge(
                            text: ankiHealth.hasPrefix("已连接") ? "已连接" : "未连接",
                            tone: ankiHealth.hasPrefix("已连接") ? .success : .danger
                        )
                    }
                }

                if let ankiHealth {
                    Text(ankiHealth)
                        .font(.caption)
                        .foregroundStyle(ankiHealth.hasPrefix("已连接") ? Color.secondary : Color.red)
                }

                if let ankiExportMessage {
                    Text(ankiExportMessage)
                        .font(.caption)
                        .foregroundStyle(ankiExportMessage.hasPrefix("已发送") ? Color.secondary : Color.red)
                }
            } header: {
                STSectionHeader(title: "Anki 生词本", systemImage: "rectangle.stack")
            }
        }
        .stFormSurface()
    }

    func loadDocumentContext() {
        documentSaveTask?.cancel()
        documentContextSavedAt = nil
        switch DocumentContextRepository.loadResult(accountID: accountStore.activeID) {
        case .loaded(let text):
            documentContextLoaded = true
            documentContextError = nil
            documentContext = text
        case .empty:
            documentContextLoaded = true
            documentContextError = nil
            documentContext = ""
        case .unavailable:
            // Keep the editor read-only for persistence until the key is
            // available again; do not schedule a save over the encrypted file.
            documentContextLoaded = false
            documentContext = ""
            documentContextError = "无法读取已加密的文档上下文。请检查钥匙串访问权限后重新打开设置；为避免覆盖原文件，自动保存已暂停。"
        }
    }

    private func clearDocumentContext(accountID: UUID) {
        guard DocumentContextRepository.clear(accountID: accountID) else {
            documentContextError = "清空失败：无法删除文档上下文文件。"
            return
        }
        guard accountID == accountStore.activeID else { return }
        documentContextLoaded = true
        documentContextError = nil
        documentContextSavedAt = nil
        documentContext = ""
    }

    private func importPDF() {
        let panel = NSOpenPanel()
        panel.title = "选择要作为上下文的 PDF"
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        let accountID = accountStore.activeID
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            self.isImportingPDF = true
            self.pdfImportMessage = nil
            Task { @MainActor in
                do {
                    let text = try await Task.detached(priority: .userInitiated) {
                        try PDFTextExtractor.extract(
                            url: url,
                            maxCharacters: DocumentContextRepository.maxStoredCharacters
                        )
                    }.value
                    guard self.accountStore.activeID == accountID else {
                        self.isImportingPDF = false
                        self.pdfImportMessage = "账户已切换，已取消这次 PDF 导入。"
                        return
                    }
                    self.documentContext = text
                    if DocumentContextRepository.write(text, accountID: accountID) {
                        self.documentContextSavedAt = Date()
                        self.pdfImportMessage = "已导入 \(text.count) 字符。翻译时只会发送与选区相关的一段。"
                    } else {
                        self.pdfImportMessage = "PDF 已读取，但无法加密或写入文档上下文；原上下文未被覆盖。"
                    }
                } catch {
                    self.pdfImportMessage = "PDF 导入失败：\(error.localizedDescription)"
                }
                self.isImportingPDF = false
            }
        }
    }

    private func testAnki() {
        isTestingAnki = true
        ankiHealth = nil
        let url = store.settings.ankiURL
        Task {
            do {
                let message = try await AnkiConnectService.test(urlString: url)
                await MainActor.run {
                    ankiHealth = message
                    isTestingAnki = false
                }
            } catch {
                await MainActor.run {
                    ankiHealth = error.localizedDescription
                    isTestingAnki = false
                }
            }
        }
    }

    private func sendFavoritesToAnki() {
        isExportingAnki = true
        ankiExportMessage = nil
        let settings = store.settings
        let accountID = accountStore.activeID
        Task {
            guard await HistoryStore.shared.encryptionAvailable else {
                await MainActor.run {
                    ankiExportMessage = HistoryCipherError.keyUnavailable.localizedDescription
                    isExportingAnki = false
                }
                return
            }
            do {
                let favorites = try await HistoryStore.shared.records(
                    accountID: accountID,
                    favoritesOnly: true,
                    limit: 100_000
                )
                guard !favorites.isEmpty else {
                    await MainActor.run {
                        ankiExportMessage = "生词本为空，先收藏几条再发送。"
                        isExportingAnki = false
                    }
                    return
                }
                let count = try await AnkiConnectService.addNotes(
                    records: favorites,
                    urlString: settings.ankiURL,
                    deck: settings.ankiDeck,
                    model: settings.ankiModel,
                    tags: settings.ankiTags
                )
                await MainActor.run {
                    ankiExportMessage = "已发送 \(count) 条到 Anki。"
                    isExportingAnki = false
                }
            } catch {
                await MainActor.run {
                    ankiExportMessage = error.localizedDescription
                    isExportingAnki = false
                }
            }
        }
    }
}
