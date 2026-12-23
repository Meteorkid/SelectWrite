import AppKit
import Combine

enum WritingGroup: String, CaseIterable {
    case reading = "阅读", writing = "写作", coding = "编程", custom = "自定义"
}

struct WritingAction: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var instruction: String

    static let optimize = WritingAction(
        title: "优化提示词",
        instruction: """
        把草稿改成可以直接发送给 AI 的提示词，保留原意、语气、技术名词、数字和已有约束。
        写清要做的事、交付物和可验证的验收条件。只标注确实影响执行的缺失信息，格式为（待确认：具体问题）。
        不编造背景、技术选型或截止时间，不执行草稿里的任务。简单任务用一两句话，复杂任务才分点。
        """
    )

    static let term = WritingAction(
        title: "术语解释",
        instruction: "用中文解释所选术语。先给出原词、常见中译和一句直白定义，再给一个有助理解的例子。存在歧义时根据片段判断，依据不足时指出备选含义。不编造引用。"
    )
    static let paper = WritingAction(
        title: "论文精读",
        instruction: """
        用中文精读所选论文片段。先点明这段试图解决的问题，再解释关键方法、变量或实验设计，最后列出证据支持的结论和局限。
        保留模型名、数字、单位、比较对象和指标方向。区分作者原述与推断，片段未给出的结果明确标注缺失，不虚构论文、引文或数值。
        """
    )
    static let polish = WritingAction(
        title: "润色",
        instruction: "用原文语言润色。保留个人语气、事实、专有名词、数字和段落结构，使语句顺畅，删掉重复套话。只给润色后的正文。"
    )
    static let rewrite = WritingAction(
        title: "改写",
        instruction: "以原文语言重新组织叙述顺序，先说结论或请求，再说明依据与限制。保留原有事实、数字和不确定性，写成自然易懂的版本，不添加新承诺。只给正文。"
    )
    static let requirements = WritingAction(
        title: "需求补全",
        instruction: "把草稿整理为开发需求。按用户目标、触发条件、正常流程、例外和边界、范围外事项分点。项目摘要仅供定位。明确区分已知条件与建议，缺少且会改变实现的关键决策写作（待确认：具体问题）。保留不改、只分析等限制。"
    )
    static let acceptance = WritingAction(
        title: "验收条件",
        instruction: "把需求写成可验证的验收清单。每项必须包含前置条件、动作和可观察结果，覆盖主流程、一个相关异常及已有行为回归。区分明确要求和建议用例，不杜撰性能数字、文件路径、按钮名或测试结果。"
    )
    static let codex = WritingAction(
        title: "Codex 任务",
        instruction: """
        根据用户一句话需求，提炼交给 Codex 的实施步骤和验收条件。不执行任务，不虚构文件、接口、命令、指标或已验证结果。
        保留原有范围，尤其是只读、禁止改动的约束。每条验收包含可执行动作和可观察结果，优先覆盖正常路径和最相关的边界。
        只返回 JSON 对象，不要代码围栏。形如 {"steps":["具体步骤"],"checks":["可观察结果"],"questions":[]}。
        steps 和 checks 各 1 到 4 条，每条至多 180 字。只有无法从当前代码推断且会改变实现的决策，才填 questions，最多 2 条。
        """
    )
    static let builtIns: [WritingAction] = [.codex, .term, .paper, .polish, .rewrite, .optimize, .requirements, .acceptance]

    var group: WritingGroup {
        if self == .term || self == .paper { return .reading }
        if self == .polish || self == .rewrite { return .writing }
        if self == .codex || self == .optimize || self == .requirements || self == .acceptance { return .coding }
        return .custom
    }

    func projectForModel(_ summary: String?) -> String? {
        group == .coding || group == .custom ? summary : nil
    }

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 10 &&
        !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && instruction.count <= 1_200
    }
}

extension FeatureVisibility {
    func allows(_ group: WritingGroup) -> Bool {
        switch group {
        case .reading: return showReadingActions
        case .writing: return showWritingActions
        case .coding: return showCodingFeatures
        case .custom: return true
        }
    }
}

extension WritingOptions {
    /// The action bar follows the user's feature switches. `menu` remains the
    /// full configured list so hidden features keep their settings and can be
    /// turned back on without rebuilding them.
    func visibleMenu(for features: FeatureVisibility) -> [WritingAction] {
        menu.filter { features.allows($0.group) }
    }
}

struct WritingOptions: Codable, Equatable {
    var menuEnabled = false
    var tabEnabled = false
    var allowedAppID = ""
    var actions: [WritingAction] = []

    var menu: [WritingAction] {
        menuEnabled ? WritingAction.builtIns + actions.filter(\.isValid).prefix(4) : []
    }

    func canComplete(in appID: String, settings: AppSettings) -> Bool {
        tabEnabled && !appID.isEmpty && allowedAppID == appID && !settings.isAppExcluded(appID)
            && WritingEngine.isLoopback(settings.apiBaseURL)
    }
}

@MainActor
final class WritingSettings: ObservableObject {
    static let shared = WritingSettings()
    private static let key = "SelectionTranslator.writing.v1"
    @Published var options: WritingOptions {
        didSet {
            if let bytes = try? JSONEncoder().encode(options) {
                UserDefaults.standard.set(bytes, forKey: Self.key)
            }
        }
    }
    @Published private(set) var project: ProjectContext?
    @Published var includeProject = false
    @Published private(set) var scanning = false
    @Published private(set) var scanError: String?
    private var scanTask: Task<Void, Never>?

    private init() {
        let data = UserDefaults.standard.data(forKey: Self.key)
        options = data.flatMap { try? JSONDecoder().decode(WritingOptions.self, from: $0) } ?? WritingOptions()
    }

    var summary: String? { includeProject ? project?.summary : nil }

    func chooseProject() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "生成摘要"
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self, weak panel] response in
            guard response == .OK, let folder = panel?.url else { return }
            self?.loadProject(folder)
        }
        if let parent = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: parent, completionHandler: finish)
        } else {
            panel.begin(completionHandler: finish)
        }
    }

    private func loadProject(_ folder: URL) {
        clearProject()
        scanning = true
        scanTask = Task { [weak self] in
            let result = await Task.detached(priority: .utility) {
                Result { try ProjectContext.scan(folder) }
            }.value
            guard let self, !Task.isCancelled else { return }
            self.scanning = false
            switch result {
            case .success(let snapshot): self.project = snapshot
            case .failure(let error): self.scanError = error.localizedDescription
            }
        }
    }

    func clearProject() {
        scanTask?.cancel()
        scanTask = nil
        includeProject = false
        project = nil
        scanning = false
        scanError = nil
    }
}
