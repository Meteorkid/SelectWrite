import SwiftUI
import AppKit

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

                Menu {
                    if addableApps.isEmpty {
                        Text("没有可添加的前台 App")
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

                Text("排除后鼠标划词不出现“译”图标，快捷键也会提示已排除；剪贴板、输入翻译和截图 OCR 不受影响。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                STSectionHeader(title: "按 App 排除", systemImage: "app.dashed")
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

    private func appDisplayName(for bundleID: String) -> String {
        NSWorkspace.shared.runningApplications
            .first { $0.bundleIdentifier == bundleID }?
            .localizedName ?? bundleID
    }
}
