import SwiftUI

extension SettingsView {
    var accountTab: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.12))
                        Image(systemName: accountStore.activeProfile.avatarSymbol)
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 48, height: 48)
                    .overlay {
                        Circle()
                            .strokeBorder(Color.accentColor.opacity(0.20), lineWidth: 1)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            Text(accountStore.activeProfile.name)
                                .font(.system(size: 16, weight: .semibold))

                            Button {
                                renameText = accountStore.activeProfile.name
                                showingRenameAccount = true
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 18, height: 18)
                                    .background(Color.primary.opacity(0.045), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("重命名账户")
                        }

                        Text("本地账户 · 创建于 \(accountStore.activeProfile.createdAt.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        newAccountName = ""
                        showingNewAccount = true
                    } label: {
                        Label("新建", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.vertical, 2)

                LabeledContent("切换账户") {
                    Picker("", selection: Binding(
                        get: { accountStore.activeID },
                        set: { accountStore.switchTo($0) }
                    )) {
                        ForEach(accountStore.profiles) { profile in
                            Text(profile.name).tag(profile.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }

                HStack {
                    Text("删除只影响这个本地账户入口，不会删除历史记录。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("删除当前账户", role: .destructive) {
                        showingDeleteAccount = true
                    }
                    .buttonStyle(.borderless)
                    .disabled(accountStore.profiles.count <= 1)
                }
            } header: {
                STSectionHeader(title: "账户", systemImage: "person.crop.circle")
            }

            Section {
                HStack(spacing: 9) {
                    ForEach(LocalAccountStore.avatarSymbols, id: \.self) { symbol in
                        Button {
                            accountStore.setAvatar(symbol)
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(
                                        accountStore.activeProfile.avatarSymbol == symbol
                                            ? Color.accentColor.opacity(0.14)
                                            : Color.primary.opacity(0.045)
                                    )
                                Image(systemName: symbol)
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(
                                        accountStore.activeProfile.avatarSymbol == symbol
                                            ? Color.accentColor
                                            : Color.secondary
                                    )
                            }
                            .frame(width: 34, height: 34)
                            .overlay {
                                Circle()
                                    .strokeBorder(
                                        accountStore.activeProfile.avatarSymbol == symbol
                                            ? Color.accentColor.opacity(0.55)
                                            : Color.primary.opacity(0.07),
                                        lineWidth: 1
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                        .help("切换头像")
                    }
                }
                .padding(.vertical, 2)
            } header: {
                STSectionHeader(title: "头像", systemImage: "person.crop.circle.badge.checkmark")
            }

            Section {
                HStack(spacing: 8) {
                    STStatTile(value: "\(profileStats.total)", label: "翻译记录")
                    STStatTile(value: "\(profileStats.favorites)", label: "生词本")
                    STStatTile(value: "\(profileStats.characters)", label: "累计原文")
                }

                Text("数据来自本机 SQLite，按账户隔离，不会上传云端。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                STSectionHeader(title: "本机数据", systemImage: "internaldrive")
            }
        }
        .stFormSurface()
        .task(id: accountStore.activeID) {
            refreshProfileStats()
        }
    }
}
