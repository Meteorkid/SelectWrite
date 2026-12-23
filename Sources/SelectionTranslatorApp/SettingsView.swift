import SwiftUI
import AppKit

private enum SettingsDefaultsKey {
    static let lastTab = "SelectionTranslator.settings.lastTab"
}

private enum SettingsTab: String, CaseIterable, Identifiable {
    case account
    case translation
    case context
    case writing
    case shortcuts
    case data

    var id: String { rawValue }

    var title: String {
        switch self {
        case .account: return "账户"
        case .translation: return "翻译"
        case .context: return "上下文"
        case .writing: return "AI 助手"
        case .shortcuts: return "快捷键"
        case .data: return "数据与权限"
        }
    }

    var icon: String {
        switch self {
        case .account: return "person.crop.circle"
        case .translation: return "character.bubble"
        case .context: return "doc.text"
        case .writing: return "wand.and.stars"
        case .shortcuts: return "command"
        case .data: return "externaldrive"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var accountStore: LocalAccountStore
    var onOpenLibrary: () -> Void
    var onRunOCR: () -> Void
    var onOpenInput: () -> Void
    var onCheckForUpdates: () -> Void
    var onOpenPrivacy: () -> Void
    var onShowOnboarding: () -> Void

    @State var apiKey = ""
    @State var apiKeyLoaded = false
    @State var apiKeyError: String?
    @State var apiKeySavedNote: String?
    @State var apiKeyPersisted = ""
    @State var showKey = false
    @State private var selectedTab: SettingsTab = {
        if let raw = ProcessInfo.processInfo.environment["ST_SETTINGS_TAB"],
           let tab = SettingsTab(rawValue: raw) {
            return tab
        }
        if let raw = UserDefaults.standard.string(forKey: SettingsDefaultsKey.lastTab),
           let tab = SettingsTab(rawValue: raw) {
            return tab
        }
        return .account
    }()
    @State var ollamaModels: [String] = []
    @State var profileStats = HistoryStats()
    @State var historyRecoveryBackupPath: String?
    @State var health: ProviderHealthResult?
    @State var isTesting = false
    @State var showingNewAccount = false
    @State var newAccountName = ""
    @State var showingRenameAccount = false
    @State var renameText = ""
    @State var showingDeleteAccount = false
    @State var documentContext = ""
    @State var documentContextLoaded = true
    @State var documentContextError: String?
    @State var documentContextSavedAt: Date?
    @State var showingShortcutResetConfirmation = false
    @State var showingClearContextConfirmation = false
    @State var clearContextAccountID: UUID?
    @State var newGlossaryTerm = ""
    @State var newGlossaryTranslation = ""
    @State var glossaryMessage: String?
    @State var pdfImportMessage: String?
    @State var isImportingPDF = false
    @State var ankiHealth: String?
    @State var ankiExportMessage: String?
    @State var isTestingAnki = false
    @State var isExportingAnki = false
    @State var documentSaveTask: Task<Void, Never>?
    @State var apiKeySaveTask: Task<Void, Never>?
    @StateObject var launchAtLogin = LaunchAtLoginController()
    @StateObject var licenseStore = SoftwareLicenseStore.shared
    @State var licenseCode = ""
    @State var showingLicenseDeactivateConfirmation = false
    @FocusState var contextFocused: Bool
    @Environment(\.stAppearance) var stAppearance

    var body: some View {
        VStack(spacing: 0) {
            settingsHeader
            Divider().opacity(0.45)

            settingsTabBar

            Group {
                switch selectedTab {
                case .account:
                    accountTab
                case .translation:
                    translationTab
                case .context:
                    contextTab
                case .writing:
                    SettingsWritingTab(store: store, writing: .shared)
                case .shortcuts:
                    shortcutsTab
                case .data:
                    dataTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: STTheme.settingsWidth, height: STTheme.settingsHeight)
        .background(STWindowBackdrop(appearance: store.settings.appearance))
        .stAppearance(store.settings.appearance)
        .animation(.easeInOut(duration: 0.22), value: store.settings.appearance)
        .onChange(of: selectedTab) { _, tab in
            UserDefaults.standard.set(tab.rawValue, forKey: SettingsDefaultsKey.lastTab)
        }
        .onChange(of: apiKey) { _, newValue in
            // A failed Keychain read must not be mistaken for an empty key,
            // but typing a non-empty replacement is an explicit choice and
            // resumes persistence.
            guard apiKeyLoaded || !newValue.isEmpty else { return }
            apiKeyLoaded = true
            apiKeyError = nil
            // Loading the stored value and reverting an edit both match the
            // persisted value; neither should rewrite the Keychain item.
            if newValue == apiKeyPersisted {
                apiKeySaveTask?.cancel()
                apiKeySavedNote = nil
                return
            }
            apiKeySavedNote = nil
            // Avoid deleting and re-adding the Keychain item on every
            // keystroke while the user is typing a key.
            apiKeySaveTask?.cancel()
            apiKeySaveTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { return }
                if KeychainStore.save(newValue, key: "apiKey") {
                    self.apiKeyPersisted = newValue
                    self.apiKeySavedNote = "已保存到钥匙串"
                } else {
                    self.apiKeyError = "无法写入钥匙串，API Key 没有保存。"
                }
            }
        }
        .onDisappear {
            apiKeySaveTask?.cancel()
            guard apiKeyLoaded else { return }
            if apiKey != apiKeyPersisted,
               KeychainStore.save(apiKey, key: "apiKey") {
                apiKeyPersisted = apiKey
            } else if apiKey != apiKeyPersisted {
                apiKeyError = "无法写入钥匙串，API Key 没有保存。"
            }
            documentSaveTask?.cancel()
            if documentContextLoaded {
                DocumentContextRepository.write(documentContext, accountID: accountStore.activeID)
            }
        }
        .onAppear {
            historyRecoveryBackupPath = UserDefaults.standard.string(
                forKey: HistoryStore.recoveryBackupDefaultsKey
            )
            refreshOllama()
            refreshProfileStats()
            loadDocumentContext()
            loadAPIKey()
            launchAtLogin.refresh()
            licenseStore.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            // Recovery can happen while this window is open (e.g. the user
            // opens the library first). Surface the backup path immediately.
            historyRecoveryBackupPath = UserDefaults.standard.string(
                forKey: HistoryStore.recoveryBackupDefaultsKey
            )
        }
        .onChange(of: accountStore.activeID) { oldID, newID in
            guard oldID != newID else { return }
            // The edited text still belongs to the previous account at this
            // point. Keep the debounced change instead of cancelling it and
            // silently losing the last keystrokes after a profile switch.
            let previousText = documentContext
            let previousLoaded = documentContextLoaded
            documentSaveTask?.cancel()
            var previousSaveFailed = false
            if previousLoaded {
                previousSaveFailed = !DocumentContextRepository.write(
                    previousText,
                    accountID: oldID
                )
            }
            refreshProfileStats()
            loadDocumentContext()
            if previousSaveFailed {
                documentContextError = "切换账户时，上一个账户的文档上下文未能保存。"
            }
            pdfImportMessage = nil
            ankiExportMessage = nil
            ankiHealth = nil
        }
        .onChange(of: documentContext) { _, newValue in
            // Never auto-save a failed load back to disk: a Keychain denial
            // must not look like an empty document and delete the encrypted
            // context during the initial render.
            guard documentContextLoaded else { return }
            // Encrypting and writing the whole article on every keystroke
            // causes visible input lag. Coalesce edits into one write.
            documentContextSavedAt = nil
            documentSaveTask?.cancel()
            let accountID = accountStore.activeID
            documentSaveTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled else { return }
                if DocumentContextRepository.write(newValue, accountID: accountID) {
                    documentContextError = nil
                    documentContextSavedAt = Date()
                } else {
                    documentContextError = "自动保存失败：无法加密或写入文档上下文。原文件未被覆盖。"
                }
            }
        }
        .alert("删除当前本地账户？", isPresented: $showingDeleteAccount) {
            Button("删除", role: .destructive) {
                accountStore.deleteProfile(accountStore.activeID)
                documentSaveTask?.cancel()
                loadDocumentContext()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只会删除这个账户的切换入口；历史数据库里该账户的记录仍会保留。")
        }
        .alert("重命名账户", isPresented: $showingRenameAccount) {
            TextField("账户名称", text: $renameText)
            Button("取消", role: .cancel) {}
            Button("保存") {
                accountStore.renameActive(renameText)
            }
        }
        .sheet(isPresented: $showingNewAccount) {
            VStack(alignment: .leading, spacing: 14) {
                Text("新建本地账户")
                    .font(.system(size: 17, weight: .semibold))
                Text("账户与历史只在本机保存，不上传云端。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("账户名称", text: $newAccountName)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("取消") { showingNewAccount = false }
                    Button("创建") {
                        accountStore.createProfile(named: newAccountName)
                        showingNewAccount = false
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(20)
            .frame(width: 340, height: 190)
        }
    }

    private var settingsTabBar: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTab.allCases) { tab in
                Button {
                    withAnimation(.easeOut(duration: 0.14)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11, weight: .medium))
                        Text(tab.title)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(selectedTab == tab ? Color.primary : Color.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(
                                selectedTab == tab
                                    ? (stAppearance == .liquidGlass
                                        ? Color.accentColor.opacity(0.16)
                                        : Color.primary.opacity(0.10))
                                    : Color.clear
                            )
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings-tab-\(tab.rawValue)")
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .stGlassCapsule()
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
    }

    private var settingsHeader: some View {
        HStack(spacing: 12) {
            STBrandMark(size: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(AppVersion.product)
                        .font(.system(size: 14, weight: .semibold))
                    Text(AppVersion.englishName)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Text(AppVersion.mission)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 10) {
                Picker("外观", selection: $store.settings.appearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { appearance in
                        Text(appearance.displayName).tag(appearance)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .frame(width: 146)
                .help("切换界面主题")

                Text(versionText)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.055), in: Capsule())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 11)
        .background(STHeaderSurface())
    }

    private var versionText: String {
        AppVersion.display
    }

    func fieldRow<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12))
            Spacer(minLength: 16)
            content()
                .labelsHidden()
        }
    }

    private func loadAPIKey() {
        apiKeySavedNote = nil
        switch KeychainStore.readResult(key: "apiKey") {
        case .found(let value):
            apiKeyLoaded = true
            apiKeyError = nil
            apiKeyPersisted = value
            apiKey = value
        case .missing:
            apiKeyLoaded = true
            apiKeyError = nil
            apiKeyPersisted = ""
            apiKey = ""
        case .failed:
            // Keep the field editable but do not persist its initial empty
            // value over the existing secret.
            apiKeyLoaded = false
            apiKeyPersisted = ""
            apiKey = ""
            apiKeyError = "无法读取钥匙串中的 API Key。重新输入可覆盖保存；关闭设置不会清除原值。"
        }
    }

    func refreshProfileStats() {
        let accountID = accountStore.activeID
        Task {
            let stats = (try? await HistoryStore.shared.stats(accountID: accountID)) ?? HistoryStats()
            await MainActor.run {
                guard accountStore.activeID == accountID else { return }
                profileStats = stats
            }
        }
    }
}
