import SwiftUI

@MainActor
struct SetupModelStep: View {
    @ObservedObject var store: SettingsStore

    private enum Status: Equatable {
        case idle, searching, unavailable, empty, ready, verifying, failed, changed, verified
    }

    @State private var status = Status.idle
    @State private var models: [String] = []
    @State private var selected = ""
    @State private var operation: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.settings.features.showCodingFeatures
                ? "这一步可以跳过。菜单栏的「生成 Codex 任务」在本机运行，无需模型或 API Key。"
                : "这一步可以跳过。输入翻译、剪贴板翻译和系统词典无需模型或 API Key。")
                .fixedSize(horizontal: false, vertical: true)

            STPanelSurface {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("本机 Ollama", systemImage: "desktopcomputer").font(.headline)
                        Spacer()
                        Text("当前配置  \(store.settings.providerName) · \(store.settings.model)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Text("先打开 Ollama，再检测并选择模型。验证时只发送固定短句到本机，成功后切换翻译和写作模型，保留原有密钥。")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button(status == .idle ? "检测本机模型" : "重新检测", action: search)
                            .accessibilityIdentifier("setup.scanOllama")
                        if !models.isEmpty {
                            Picker("本机模型", selection: $selected) {
                                ForEach(models, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            .onChange(of: selected) { _, _ in status = .ready }
                            Button("验证并使用", action: verify)
                                .buttonStyle(.borderedProminent)
                                .accessibilityIdentifier("setup.verifyOllama")
                        }
                    }
                    .disabled(operation != nil)

                    feedback
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 5) {
                Label("使用在线模型", systemImage: "network").font(.headline)
                Text("打开「设置 → 翻译」，选择服务，核对 API 地址、模型名，填写 API Key 后点「测试连接」。在线服务会收到待处理文本。Tab 补全仅支持本机模型。")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout)
        .onDisappear {
            operation?.cancel()
            operation = nil
            if status == .searching || status == .verifying { status = models.isEmpty ? .idle : .ready }
        }
    }

    @ViewBuilder private var feedback: some View {
        switch status {
        case .idle, .ready:
            EmptyView()
        case .searching, .verifying:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(status == .searching ? "正在检测本机模型…" : "正在验证，首次加载可能需要几十秒。请稍候…")
            }
        case .unavailable:
            VStack(alignment: .leading, spacing: 4) {
                Text("无法连接本机服务。请打开 Ollama，确认它在 127.0.0.1:11434 运行后点「重新检测」。")
                Link("尚未安装？下载 Mac 版 Ollama", destination: URL(string: "https://ollama.com/download/mac")!)
            }
        case .empty:
            VStack(alignment: .leading, spacing: 4) {
                Text("已连接，但没有本机模型。打开「终端」执行下面的命令，下载完成后点「重新检测」。")
                Text("ollama pull qwen2.5:3b").font(.body.monospaced()).textSelection(.enabled)
            }
        case .failed:
            Label("未收到有效回复，已保留原配置。请确认 Ollama 正在运行，重试或改选对话模型。", systemImage: "exclamationmark.triangle")
        case .changed:
            Text("验证期间设置已变更。已保留最新配置，请重新验证。")
        case .verified:
            if store.settings == LocalOllama.configured(store.settings, model: selected) {
                Label("已收到模型回复，正在使用 \(selected)。", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        }
    }

    private func search() {
        status = .searching
        operation = Task {
            let result = try? await LocalOllama.models()
            guard !Task.isCancelled else { return }
            operation = nil
            models = result ?? []
            selected = LocalOllama.preferred(in: models, current: store.settings.model) ?? ""
            status = result == nil ? .unavailable : (models.isEmpty ? .empty : .ready)
        }
    }

    private func verify() {
        guard models.contains(selected) else { return }
        let original = store.settings
        let candidate = LocalOllama.configured(original, model: selected)
        status = .verifying
        operation = Task {
            let reply = try? await WritingEngine.generate(
                action: .polish, text: "今天的天气很好。", project: nil, settings: candidate
            )
            guard !Task.isCancelled else { return }
            operation = nil
            guard reply != nil else {
                status = .failed
                return
            }
            guard original == store.settings else {
                status = .changed
                return
            }
            store.settings = candidate
            status = .verified
        }
    }
}
