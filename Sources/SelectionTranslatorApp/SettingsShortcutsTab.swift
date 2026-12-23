import SwiftUI

extension SettingsView {
    var shortcutsTab: some View {
        Form {
            if !store.settings.hotkeys.warnings.isEmpty {
                Section {
                    ForEach(store.settings.hotkeys.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section {
                HotKeyRow(title: "划词翻译", binding: $store.settings.hotkeys.selection)
                HotKeyRow(title: "剪贴板翻译", binding: $store.settings.hotkeys.clipboard)
                HotKeyRow(title: "输入翻译", binding: $store.settings.hotkeys.input)
                HotKeyRow(title: "截图 OCR", binding: $store.settings.hotkeys.ocr)
                HotKeyRow(title: "静默 OCR", binding: $store.settings.hotkeys.silentOCR)
                HotKeyRow(title: "历史与生词本", binding: $store.settings.hotkeys.library)
                HotKeyRow(title: "打开设置", binding: $store.settings.hotkeys.settings)
            } header: {
                STSectionHeader(title: "全局快捷键", systemImage: "command")
            }

            Section {
                Text("快捷键至少需要一个修饰键（⌘/⌥/⌃/⇧），修改后立即生效并保存。冲突的组合会被跳过；上方会提示具体原因。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button("恢复默认快捷键") {
                    showingShortcutResetConfirmation = true
                }
                .buttonStyle(.bordered)
            } header: {
                STSectionHeader(title: "默认与冲突", systemImage: "arrow.counterclockwise")
            }
        }
        .stFormSurface()
        .confirmationDialog(
            "恢复默认快捷键？",
            isPresented: $showingShortcutResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("恢复默认", role: .destructive) {
                store.settings.hotkeys = .default
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会覆盖你当前设置的全部全局快捷键。")
        }
    }
}

private struct HotKeyRow: View {
    let title: String
    @Binding var binding: HotKeyBinding

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .frame(width: 118, alignment: .leading)

            Picker("", selection: $binding.key) {
                ForEach(HotKeyKey.allCases.sorted { $0.displayName < $1.displayName }, id: \.rawValue) { key in
                    Text(key.displayName).tag(key)
                }
            }
            .labelsHidden()
            .frame(width: 62)

            modifierButton("⌘", active: binding.command) { binding.command.toggle() }
            modifierButton("⌥", active: binding.option) { binding.option.toggle() }
            modifierButton("⌃", active: binding.control) { binding.control.toggle() }
            modifierButton("⇧", active: binding.shift) { binding.shift.toggle() }

            Spacer()

            Text(binding.display)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.07), in: Capsule())
                .frame(width: 74, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    private func modifierButton(_ symbol: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? Color.accentColor : Color.secondary)
                .frame(width: 26, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            active ? Color.accentColor.opacity(0.28) : Color.primary.opacity(0.06),
                            lineWidth: 0.8
                        )
                }
        }
        .buttonStyle(.plain)
    }
}

