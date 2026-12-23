import SwiftUI
import AppKit
import UniformTypeIdentifiers

private struct RunningAppOption: Identifiable {
    let id: String
    let name: String
}

extension SettingsView {
    var dataTab: some View {
        Form {
            Section {
                PermissionGuide()
                Text("选区翻译 \(store.settings.hotkeys.selection.display) 需要辅助功能。剪贴板翻译 \(store.settings.hotkeys.clipboard.display) 和输入翻译 \(store.settings.hotkeys.input.display) 无需授权。截图翻译 \(store.settings.hotkeys.ocr.display) 和静默识字 \(store.settings.hotkeys.silentOCR.display) 需要屏幕录制。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                STSectionHeader(title: "权限", systemImage: "lock.shield")
            }

            Section {
                HStack(spacing: 8) {
                    Button {
                        onOpenLibrary()
                    } label: {
                        Label("历史与生词本", systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        onOpenInput()
                    } label: {
                        Label("输入翻译", systemImage: "keyboard")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        onRunOCR()
                    } label: {
                        Label("截图 OCR", systemImage: "viewfinder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()
                }
            } header: {
                STSectionHeader(title: "工具", systemImage: "wrench.and.screwdriver")
            }

            Section {
                Toggle(
                    "登录时自动启动",
                    isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.setEnabled($0) }
                    )
                )

                HStack(spacing: 8) {
                    Text("状态：\(launchAtLogin.statusText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if launchAtLogin.errorMessage != nil {
                        Button("打开登录项设置") {
                            launchAtLogin.openSystemSettings()
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }

                if let error = launchAtLogin.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("菜单栏 App 建议开启。开发目录中的构建可能无法注册登录项，安装到“应用程序”后再开启。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                STSectionHeader(title: "启动", systemImage: "power")
            }

            if let backupPath = historyRecoveryBackupPath {
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("历史数据库曾损坏，已重建为空库。原文件已备份，可用 SQLite 恢复工具尝试找回记录。")
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(backupPath)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .lineLimit(3)
                            Button("已查看，清除提示") {
                                UserDefaults.standard.removeObject(
                                    forKey: HistoryStore.recoveryBackupDefaultsKey
                                )
                                historyRecoveryBackupPath = nil
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }
                    }
                } header: {
                    STSectionHeader(
                        title: "历史数据库恢复",
                        systemImage: "externaldrive.badge.exclamationmark"
                    )
                }
            }

            Section {
                if store.settings.excludedBundleIDs.isEmpty {
                    Text("目前没有排除的 App。终端、密码框和某些 Electron App 可以在下面加入排除名单。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(store.settings.excludedBundleIDs, id: \.self) { bundleID in
                        HStack(spacing: 8) {
                            Text(appDisplayName(for: bundleID))
                                .font(.system(size: 12))
                            Text(bundleID)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                store.settings.excludedBundleIDs.removeAll { $0 == bundleID }
                            } label: {
                                Image(systemName: "trash")
                                    .frame(width: 16)
                            }
                            .buttonStyle(.borderless)
                            .help("从这个排除名单移除")
                        }
                    }
                }

                HStack(spacing: 8) {
                    Menu {
                        if addableApps.isEmpty {
                            Text("没有可添加的正在运行 App")
                        } else {
                            ForEach(addableApps) { app in
                                Button(app.name) {
                                    guard !store.settings.excludedBundleIDs.contains(app.id) else { return }
                                    store.settings.excludedBundleIDs.append(app.id)
                                }
                            }
                        }
                    } label: {
                        Label("添加正在运行的 App", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        chooseAppsToExclude()
                    } label: {
                        Label("选择应用…", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("从“应用程序”或任意位置选择未运行的应用")
                }

                Text("排除后鼠标划词不出现“译”图标，快捷键也会提示已排除；剪贴板、输入翻译和截图 OCR 不受影响。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                STSectionHeader(title: "按 App 排除", systemImage: "app.dashed")
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: licenseStore.status.isActivated
                            ? "checkmark.seal.fill" : "key.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(licenseStore.status.isActivated ? .green : .secondary)
                        Text(licenseStore.statusTitle)
                            .font(.system(size: 13, weight: .semibold))
                        if licenseStore.isBusy {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                    Text(licenseStore.statusDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("SelectWrite 采用 Apache-2.0 开源，随 Mac 桌面效率包免费附赠。激活用于确认官方构建与支持权益，最多绑定 \(SoftwareLicenseConfig.maxDevices) 台设备，可解绑换机；自行从源码编译不受激活限制。试用或激活到期都不会删除历史、生词本和设置。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !licenseStore.hasActivation {
                    HStack(spacing: 8) {
                        TextField("输入激活码", text: $licenseCode)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))
                            .autocorrectionDisabled()
                            .onSubmit { activateLicense() }
                        Button("激活") { activateLicense() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(
                                licenseStore.isBusy
                                    || licenseCode.trimmingCharacters(
                                        in: .whitespacesAndNewlines
                                    ).isEmpty
                            )
                    }
                }

                HStack(spacing: 8) {
                    if licenseStore.hasActivation {
                        Button("刷新状态") {
                            Task { await licenseStore.refresh() }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(licenseStore.isBusy)

                        Button("解绑这台设备") {
                            showingLicenseDeactivateConfirmation = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(licenseStore.isBusy)
                    } else {
                        Button("同步 7 天试用") {
                            Task { await licenseStore.syncTrial() }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(licenseStore.isBusy)
                    }
                    Spacer()
                }
                .confirmationDialog(
                    "解绑这台设备？",
                    isPresented: $showingLicenseDeactivateConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("解绑", role: .destructive) {
                        Task { await licenseStore.deactivate() }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("解绑后这台设备释放一个激活名额，可在另一台设备激活。本地历史、生词本和设置都会保留。")
                }

                if let message = licenseStore.message {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                STSectionHeader(title: "官方构建与激活", systemImage: "key.fill")
            }

            Section {
                HStack(spacing: 8) {
                    Button("检查更新") { onCheckForUpdates() }
                        .buttonStyle(.bordered)

                    Text("由 Sparkle 检查、验证 EdDSA 签名并安装；自动检查每天最多一次。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.green)
                    Text("更新源：GitHub appcast；不会上传翻译内容或本地历史。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                STSectionHeader(title: "更新", systemImage: "arrow.triangle.2.circlepath")
            }

            Section {
                HStack(spacing: 8) {
                    Button {
                        onOpenPrivacy()
                    } label: {
                        Label("查看隐私说明", systemImage: "lock.shield")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        onShowOnboarding()
                    } label: {
                        Label("重新打开配置向导", systemImage: "sparkles")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()
                }

                Text("历史、生词本和 API Key 默认保存在本机。翻译与 AI 动作会向所选模型发送相关文本。生成任务稿在本机完成，点击「AI 细化」才会请求模型。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                STSectionHeader(title: "隐私与引导", systemImage: "hand.raised")
            }

            Section {
                HStack(spacing: 10) {
                    Button("清空翻译缓存") {
                        TranslationCache.shared.clear()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Text("缓存只存在内存里，退出 App 自动消失。")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()
                }
            } header: {
                STSectionHeader(title: "缓存", systemImage: "memorychip")
            }

        }
        .stFormSurface()
    }

    private func activateLicense() {
        let code = licenseCode
        Task {
            if await licenseStore.activate(code: code) {
                // The code itself is never stored; clear the field once the
                // server has accepted it.
                licenseCode = ""
            }
        }
    }

    private var addableApps: [RunningAppOption] {
        let ownBundleID = Bundle.main.bundleIdentifier
        let excluded = Set(store.settings.excludedBundleIDs)
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications.compactMap { app in
            guard let bundleID = app.bundleIdentifier,
                  bundleID != ownBundleID,
                  !excluded.contains(bundleID),
                  app.activationPolicy == .regular,
                  seen.insert(bundleID).inserted else { return nil }
            return RunningAppOption(
                id: bundleID,
                name: app.localizedName ?? bundleID
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func chooseAppsToExclude() {
        let panel = NSOpenPanel()
        panel.title = "选择要排除的 App"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.begin { response in
            guard response == .OK else { return }
            let ownBundleID = Bundle.main.bundleIdentifier?.lowercased()
            for url in panel.urls {
                guard let id = Bundle(url: url)?.bundleIdentifier, !id.isEmpty,
                      id.lowercased() != ownBundleID,
                      !store.settings.excludedBundleIDs.contains(id) else { continue }
                store.settings.excludedBundleIDs.append(id)
            }
        }
    }

    private func appDisplayName(for bundleID: String) -> String {
        if let running = NSWorkspace.shared.runningApplications
            .first(where: { $0.bundleIdentifier == bundleID })?
            .localizedName, !running.isEmpty {
            return running
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
           let bundle = Bundle(url: url) {
            let displayName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            let bundleName = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            if let name = displayName, !name.isEmpty { return name }
            if let name = bundleName, !name.isEmpty { return name }
            return url.deletingPathExtension().lastPathComponent
        }
        return bundleID
    }
}
