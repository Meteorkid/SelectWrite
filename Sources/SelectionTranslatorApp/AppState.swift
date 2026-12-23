import Foundation
import AppKit
import Combine
import os.log

@MainActor
final class AppState: ObservableObject {
    @MainActor static private(set) var shared: AppState?
    private let log = Logger(subsystem: "com.meteor.SelectionTranslator", category: "app")
    let settingsStore = SettingsStore()
    let accountStore = LocalAccountStore()

    private let panelController = TranslationPanelController()
    private let settingsWindowController = SettingsWindowController()
    private let inputWindowController = InputTranslationWindowController()
    private let libraryWindowController = LibraryWindowController()
    private let hotKeyManager = HotKeyManager()
    private let mouseSelectionMonitor = MouseSelectionMonitor()
    private let hoverWordMonitor = HoverWordMonitor()
    private let selectionIconController = SelectionIconController()
    private let writing = WritingSettings.shared
    private let writingPanel = WritingPanel()
    private let codexWindow = CodexTaskWindow()
    private let completion = CompletionMonitor()
    private var writingSink: AnyCancellable?
    private var writingEndpointSink: AnyCancellable?
    private let doubleControlMonitor = DoubleControlMonitor()
    private let onboardingController = OnboardingWindowController()

    private var captureTask: Task<Void, Never>?
    private var hasStartedUpdater = false
    private var settingsSink: AnyCancellable?
    private var accountSink: AnyCancellable?
    private var activationObserver: NSObjectProtocol?
    private var externalURLGate = ExternalURLGate()

    init() {
        AppState.shared = self
        // Parse the bundled offline dictionary off the main thread so the
        // first word selection does not hitch while the TSV is loaded.
        DispatchQueue.global(qos: .utility).async {
            OfflineDictionary.shared.preload()
        }
        panelController.appearanceProvider = { [weak self] in
            self?.settingsStore.settings.appearance ?? .native
        }
        hotKeyManager.actionHandler = { [weak self] action in
            guard let self else { return }
            switch action {
            case .selection:
                self.translateSelection()
            case .clipboard:
                self.translateClipboard()
            case .input:
                self.openInput()
            case .ocr:
                self.translateOCR()
            case .silentOCR:
                self.copyOCRText()
            case .library:
                self.openLibrary()
            case .settings:
                self.openSettings()
            }
        }
        hotKeyManager.register(settingsStore.settings.hotkeys)

        mouseSelectionMonitor.onMouseDown = { [weak self] event in
            // A click between two Control taps means the user is not doing
            // the keyboard gesture; do not let the first tap stay armed.
            self?.doubleControlMonitor.reset()
            self?.hoverWordMonitor.cancel()
            self?.selectionIconController.hideIfClickOutside(event)
        }
        doubleControlMonitor.onTrigger = { [weak self] in
            // Triggered by a keyboard gesture, so a missing selection should
            // be a silent no-op rather than an error panel.
            self?.translateSelection(showError: false)
        }
        mouseSelectionMonitor.onSelection = { [weak self] capture, point in
            self?.presentSelection(capture, near: point, honorAutoTranslate: true)
        }
        hoverWordMonitor.isPointBlocked = { [weak self] point in
            self?.selectionIconController.contains(point) == true
        }
        hoverWordMonitor.onMouseDown = { [weak self] in
            self?.selectionIconController.hide()
        }
        hoverWordMonitor.onWord = { [weak self] capture, point in
            // A hover lookup is already an explicit gesture. Keep the icon as
            // the confirmation step even when selection auto-translation is on.
            self?.presentSelection(capture, near: point, honorAutoTranslate: false)
        }
        applyMouseSelectionSettings(settingsStore.settings)
        completion.canSuggest = { [weak self] id in
            guard let self, !self.writingPanel.isVisible else { return false }
            guard self.settingsStore.settings.features.showCodingFeatures else { return false }
            return self.writing.options.canComplete(in: id, settings: self.settingsStore.settings)
        }
        completion.suggest = { [weak self] prefix in
            guard let self, let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                  self.completion.canSuggest(id) else { return nil }
            return try? await WritingEngine.generate(
                action: nil, text: prefix, project: self.writing.summary, settings: self.settingsStore.settings
            )
        }
        refreshCompletion()
        // Consent to include the project belongs to the selected model.
        writingEndpointSink = settingsStore.$settings
            .removeDuplicates { $0.apiBaseURL == $1.apiBaseURL && $0.model == $1.model }
            .dropFirst()
            .sink { [weak self] _ in self?.writing.includeProject = false }

        writingSink = writing.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            self?.selectionIconController.hide()
            self?.writingPanel.hide()
            self?.refreshCompletion()
        }

        // A translation panel belongs to the account that opened it. If the
        // user switches accounts elsewhere, hide it rather than letting an
        // old record be favorited under the new account identity.
        accountSink = accountStore.$activeID
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.panelController.hide()
                self?.selectionIconController.hide()
                self?.writingPanel.hide()
                self?.codexWindow.close()
                self?.writing.clearProject()
            }

        settingsSink = settingsStore.$settings
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] settings in
                guard let self else { return }
                self.hotKeyManager.register(settings.hotkeys)
                self.applyMouseSelectionSettings(settings)
                if !settings.features.showCodingFeatures {
                    self.codexWindow.close()
                    self.completion.configure(enabled: false)
                }
                self.writingPanel.hide()
                self.selectionIconController.hide()
                self.refreshCompletion()
            }

        // A user may grant Accessibility in System Settings while the app is
        // running. Re-apply the monitor when the app becomes active so mouse
        // selection starts without requiring a relaunch or a settings toggle.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                PermissionAssistant.shared.recheck()
            }
        }
    }

    func applyPermissionChanges() {
        applyMouseSelectionSettings(settingsStore.settings)
        refreshCompletion()
    }

    private func refreshCompletion() {
        let options = writing.options
        completion.configure(
            enabled: settingsStore.settings.features.showCodingFeatures
                && options.canComplete(in: options.allowedAppID, settings: settingsStore.settings)
                && Permissions.isAccessibilityTrusted(prompt: false)
        )
    }

    private func presentSelection(
        _ capture: CaptureResult,
        near point: NSPoint,
        honorAutoTranslate: Bool
    ) {
        guard !settingsStore.settings.isAppExcluded(capture.bundleID) else {
            selectionIconController.hide()
            return
        }

        let actions = honorAutoTranslate
            ? writing.options.visibleMenu(for: settingsStore.settings.features)
            : []
        if actions.isEmpty, honorAutoTranslate, settingsStore.settings.autoTranslateOnSelection {
            translate(capture)
            return
        }

        // Pin the original editor before the action bar appears. A repeated
        // phrase in a second text field must not become the replacement target.
        let original = actions.isEmpty ? nil : ExternalText.matching(capture)
        selectionIconController.show(
            capture: capture,
            near: point,
            anchor: capture.selectionBounds,
            hoverToTranslate: settingsStore.settings.mouseHoverTranslate,
            actions: actions,
            onWriting: { [weak self] action in
                guard let self,
                      self.writing.options.visibleMenu(for: self.settingsStore.settings.features).contains(action),
                      !self.settingsStore.settings.isAppExcluded(capture.bundleID) else { return }
                self.panelController.hide()
                self.writingPanel.show(
                    action: action, capture: capture, original: original, project: self.writing.project,
                    summary: action.projectForModel(self.writing.summary), settings: self.settingsStore.settings
                ) { [weak self] request in
                    self?.openCodexTask(request)
                }
            },
            onActivate: { [weak self] captured in
                self?.translate(captured)
            }
        )
    }

    private func applyMouseSelectionSettings(_ settings: AppSettings) {
        mouseSelectionMonitor.maxContextLength = settings.contextLength
        hoverWordMonitor.maxContextLength = settings.contextLength

        // Starting the app never asks macOS for privileges. A user can grant
        // them later via the permission guide or the selection help panel.
        let trusted = Permissions.isAccessibilityTrusted(prompt: false)
        if trusted && settings.enableMouseSelection {
            mouseSelectionMonitor.start()
            if settings.enableDoubleControlTranslate {
                doubleControlMonitor.start()
            } else {
                doubleControlMonitor.stop()
            }
        } else {
            mouseSelectionMonitor.stop()
            doubleControlMonitor.stop()
        }

        // Hover lookup is intentionally independent from mouse selection:
        // holding Control over a word should still work when the user has
        // turned off the selection icon after dragging.
        if trusted && settings.enableHoverWordCapture {
            hoverWordMonitor.start()
        } else {
            hoverWordMonitor.stop()
        }

        if !settings.enableMouseSelection && !settings.enableHoverWordCapture {
            selectionIconController.hide()
        }
    }

    // MARK: - Selection mode (needs Accessibility)

    func translateSelection(showError: Bool = true) {
        log.info("translateSelection triggered")

        guard Permissions.isAccessibilityTrusted(prompt: false) else {
            log.info("accessibility not granted; showing help panel")
            if showError {
                showPermissionHelp()
            }
            return
        }

        captureTask?.cancel()
        captureTask = Task { [weak self] in
            guard let self else { return }
            guard let capture = await SelectionCaptureService.capture(
                maxContextLength: self.settingsStore.settings.contextLength,
                useClipboardFallback: self.settingsStore.settings.useClipboardFallback
            ) else {
                guard !Task.isCancelled else { return }
                if showError {
                    self.panelController.showError(
                        "没有取到选中文字。请在 Safari、Preview、Word、VS Code 等应用里选中一段英文，再按 \(self.settingsStore.settings.hotkeys.selection.display)。"
                    )
                }
                return
            }
            guard !Task.isCancelled else { return }
            self.translate(capture)
        }
    }

    private func showPermissionHelp() {
        panelController.showPermissionHelp(
            onOpenSettings: { [weak self] in
                self?.panelController.hide()
                PermissionAssistant.shared.open(.accessibility)
            },
            onUseClipboard: { [weak self] in
                self?.translateClipboard()
            },
            onClose: { [weak self] in
                self?.panelController.hide()
            }
        )
    }

    // MARK: - Clipboard mode (no Accessibility needed)

    func translateClipboard() {
        log.info("translateClipboard triggered")
        captureTask?.cancel()

        let raw = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if raw.isEmpty {
            let pastedImage = NSPasteboard.general
                .readObjects(forClasses: [NSImage.self], options: nil)?
                .first as? NSImage
            if let pastedImage {
                guard settingsStore.settings.enableOCR else {
                    panelController.showError("截图 OCR 已在设置里关闭，剪贴板图片不会发送到识别引擎。")
                    return
                }
                captureTask = Task { [weak self] in
                    guard let self else { return }
                    do {
                        let text = try await OCRService.recognize(image: pastedImage)
                        guard !Task.isCancelled else { return }
                        self.translate(
                            CaptureResult(
                                selectedText: String(text.prefix(8_000)),
                                context: "",
                                appName: "剪贴板图片",
                                bundleID: nil,
                                windowTitle: nil,
                                source: .ocr
                            )
                        )
                    } catch is CancellationError {
                        return
                    } catch {
                        self.panelController.showError("剪贴板图片识别失败：\(error.localizedDescription)")
                    }
                }
                return
            }
            panelController.showError("剪贴板里没有文字或图片。先复制一段文字，或复制一张截图，再按 \(settingsStore.settings.hotkeys.clipboard.display)。")
            return
        }

        let text = String(raw.prefix(8_000))
        let capture = CaptureResult(
            selectedText: text,
            context: "",
            appName: "剪贴板",
            bundleID: nil,
            windowTitle: nil,
            source: .clipboard
        )
        translate(capture)
    }

    // MARK: - OCR

    func translateOCR() {
        guard settingsStore.settings.enableOCR else {
            panelController.showError("截图 OCR 已在设置里关闭。")
            return
        }

        guard ensureScreenCapturePermission() else { return }
        log.info("OCR capture start")
        captureTask?.cancel()
        captureTask = Task { [weak self] in
            guard let self else { return }
            do {
                let text = try await OCRService.captureInteractiveText()
                guard !Task.isCancelled else { return }
                guard !text.isEmpty else {
                    self.panelController.showError("没有识别到文字。")
                    return
                }
                self.translate(
                    CaptureResult(
                        selectedText: String(text.prefix(8_000)),
                        context: "",
                        appName: "截图 OCR",
                        bundleID: nil,
                        windowTitle: nil,
                        source: .ocr
                    )
                )
            } catch OCRServiceError.cancelled, is CancellationError {
                return
            } catch {
                self.panelController.showError("OCR 失败：\(error.localizedDescription)")
            }
        }
    }

    /// Easydict-style silent OCR: recognize the selected region and copy text only.
    func copyOCRText() {
        guard settingsStore.settings.enableOCR else {
            panelController.showError("截图 OCR 已在设置里关闭。")
            return
        }

        guard ensureScreenCapturePermission() else { return }
        log.info("silent OCR capture start")
        captureTask?.cancel()
        captureTask = Task { [weak self] in
            guard let self else { return }
            do {
                let text = try await OCRService.captureInteractiveText()
                guard !Task.isCancelled else { return }
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    self.panelController.showError("没有识别到文字。")
                    return
                }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(trimmed, forType: .string)
                self.log.info("silent OCR copied \(trimmed.count, privacy: .public) chars")
                NSSound(named: "Glass")?.play()
            } catch OCRServiceError.cancelled, is CancellationError {
                return
            } catch {
                self.panelController.showError("OCR 失败：\(error.localizedDescription)")
            }
        }
    }

    // MARK: - Updates

    /// Sparkle owns the update UI, feed parsing, signature verification and
    /// installation. We only start it after launch/onboarding and forward the
    /// menu's "check now" action.
    func startUpdater() {
        guard !hasStartedUpdater else { return }
        let environment = ProcessInfo.processInfo.environment
        guard environment["XCTestConfigurationFilePath"] == nil,
              environment["ST_DISABLE_UPDATER"] != "1" else {
            log.info("skipping Sparkle updater in test host")
            return
        }
        hasStartedUpdater = true
        _ = SparkleUpdater.shared
    }

    func checkForUpdates() {
        startUpdater()
        guard hasStartedUpdater else { return }
        SparkleUpdater.shared.checkForUpdates()
    }

    // MARK: - Onboarding

    @discardableResult
    func presentOnboardingIfNeeded(force: Bool = false) -> Bool {
        let forcedForQA = ProcessInfo.processInfo.environment["ST_FORCE_ONBOARDING"] == "1"
        guard force || forcedForQA || OnboardingState.shouldShow() else { return false }

        OnboardingState.beginIfNeeded()
        onboardingController.show(
            store: settingsStore,
            onOpenPrivacy: {
                SupportLinks.openPrivacy()
            },
            onComplete: { [weak self] in
                guard let self else { return }
                OnboardingState.markCompleted()
                self.applyPermissionChanges()
                self.startUpdater()
            }
        )
        return true
    }

    // MARK: - Input / library

    func openCodexTask(_ request: String? = nil) {
        guard settingsStore.settings.features.showCodingFeatures else { return }
        selectionIconController.hide()
        writingPanel.hide()
        codexWindow.show(request: request, store: settingsStore, writing: writing)
    }

    func openInput() {
        inputWindowController.show(
            store: settingsStore,
            accountStore: accountStore,
            onOpenLibrary: { [weak self] in
                self?.openLibrary()
            }
        )
    }

    func openLibrary() {
        libraryWindowController.show(accountStore: accountStore, settingsStore: settingsStore)
    }

    func openSettings() {
        settingsWindowController.show(
            store: settingsStore,
            accountStore: accountStore,
            onOpenLibrary: { [weak self] in
                self?.openLibrary()
            },
            onRunOCR: { [weak self] in
                self?.translateOCR()
            },
            onOpenInput: { [weak self] in
                self?.openInput()
            },
            onCheckForUpdates: { [weak self] in
                self?.checkForUpdates()
            },
            onOpenPrivacy: {
                SupportLinks.openPrivacy()
            },
            onShowOnboarding: { [weak self] in
                self?.presentOnboardingIfNeeded(force: true)
            }
        )
    }

    private func ensureScreenCapturePermission() -> Bool {
        guard !Permissions.hasScreenRecordingPermission() else { return true }
        let guide = PermissionGrantPolicy.current == .plusButtonOnly
            ? "在列表左下角点「＋」选择本应用并确认"
            : "将置顶小窗里的应用拖入列表并打开开关"
        panelController.showError(
            "截图 OCR 需要屏幕录制权限。打开设置后，\(guide)。也可以先用剪贴板翻译。",
            actionTitle: "打开屏幕录制设置",
            onAction: { [weak self] in
                self?.panelController.hide()
                PermissionAssistant.shared.open(.screenRecording)
            }
        )
        return false
    }

    // MARK: - URL scheme / external entry points

    func handle(_ urls: [URL], caller: ExternalURLCallerIdentity? = nil) {
        for url in urls where url.scheme?.lowercased() == "selectiontranslator" {
            handle(url, caller: caller)
        }
    }

    private func handle(_ url: URL, caller: ExternalURLCallerIdentity?) {
        guard let command = AppURLParser.parse(url) else { return }

        guard command.requiresExternalCallerVerification else {
            if case .unknown(let action) = command {
                log.info("unknown URL action: \(action, privacy: .public)")
            }
            return
        }

        // The public scheme must not let an arbitrary app read the clipboard,
        // start a screen capture, or open an app window. Translate used to be
        // the only guarded command; every known command now passes through
        // the same caller-signature check.
        guard ExternalURLCallerVerifier.isAllowed(caller) else {
            panelController.showError(
                "无法验证外部调用来源，已拒绝。请从浏览器扩展、快捷指令或 Finder 重新调用。"
            )
            return
        }

        if case .translate(let request) = command, request.text.isEmpty {
            panelController.showError("URL 里没有 text 参数。")
            return
        }

        guard externalURLGate.accept(textLength: command.externalRateLimitCharacters) else {
            panelController.showError(
                "外部调用过于频繁，或文本超过 \(ExternalURLGate.maxTextCharacters) 字符。请稍后再试。"
            )
            return
        }

        switch command {
        case .translate(let request):
            let capture = CaptureResult(
                selectedText: String(request.text.prefix(ExternalURLGate.maxTextCharacters)),
                context: String(request.context.prefix(ExternalURLGate.maxTextCharacters)),
                appName: request.appName,
                bundleID: BrowserAppCatalog.bundleID(for: request.appName),
                windowTitle: request.title,
                source: .browser,
                documentContext: String(request.documentContext.prefix(ExternalURLGate.maxTextCharacters))
            )
            translate(capture)
        case .clipboard:
            translateClipboard()
        case .input:
            openInput()
        case .ocr:
            translateOCR()
        case .silentOCR:
            copyOCRText()
        case .library:
            openLibrary()
        case .settings:
            openSettings()
        case .unknown(let action):
            log.info("unknown URL action: \(action, privacy: .public)")
        }
    }

    // MARK: - Shared translation path

    func translate(_ capture: CaptureResult) {
        writingPanel.hide()
        // A keyboard gesture or global hot key may leave the floating icon
        // behind; only one translation surface should remain visible.
        hoverWordMonitor.cancel()
        selectionIconController.hide()
        let settings = settingsStore.settings
        guard !settings.isAppExcluded(capture.bundleID) else {
            panelController.showError("已在设置里排除「\(capture.appName)」，不会在这个 App 里取词。")
            return
        }
        // A select-all in a large PDF can otherwise persist an unbounded
        // source blob and make the panel and history row enormous. The model
        // prompt already caps selection length, so cap the capture at the same
        // product boundary before it reaches history or the cache.
        let selection = String(capture.selectedText.prefix(8_000))
        let context = DocumentContextTrimmer.trim(
            capture.context,
            maxCharacters: max(0, settings.contextLength),
            selection: selection
        )
        let boundedCapture = capture
            .withSelectedText(selection)
            .withContext(context)

        let localDocument = settings.useDocumentContext
            ? DocumentContextRepository.read(accountID: accountStore.activeID)
            : ""
        // Browser entries already send the page text; do not throw it away
        // when the local document is empty or disabled.
        let parts = [localDocument, capture.documentContext]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let mergedDocument = parts.joined(separator: "\n\n")
        let limit = max(
            0,
            settings.documentContextMaxChars + (capture.documentContext.isEmpty ? 0 : capture.documentContext.count)
        )
        let trimmedDocument = DocumentContextTrimmer.trim(
            mergedDocument,
            maxCharacters: limit,
            selection: boundedCapture.selectedText
        )
        let enriched = boundedCapture.withDocumentContext(trimmedDocument)

        log.info("capture app=\(enriched.appName, privacy: .public) source=\(enriched.source.rawValue, privacy: .public) selectionLen=\(enriched.selectedText.count, privacy: .public) contextLen=\(enriched.context.count, privacy: .public) documentLen=\(enriched.documentContext.count, privacy: .public)")

        panelController.show(
            capture: enriched,
            settings: settings,
            apiKeyProvider: { KeychainStore.read(key: "apiKey") ?? "" },
            accountID: accountStore.activeID,
            onOpenLibrary: { [weak self] in
                self?.openLibrary()
            }
        )
    }
}
