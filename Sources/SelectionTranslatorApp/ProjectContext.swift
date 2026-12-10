import Foundation

/// A previewable inventory of a folder explicitly chosen by the user.
/// Only the summary is meant for prompts. Never include file contents or commands.
struct ProjectContext: Sendable {
    let name: String
    let summary: String
    private let candidates: [Candidate]

    init(name: String, summary: String) {
        self.name = name
        self.summary = summary
        candidates = []
    }

    private init(name: String, inventory: Inventory) {
        self.name = name
        summary = inventory.summary
        candidates = inventory.paths.filter { !$0.hasSuffix(".xcodeproj") }.map(Candidate.init)
    }

    static func scan(_ root: URL) throws -> ProjectContext {
        guard root.isFileURL, root.host?.isEmpty != false else { throw ScanError.invalidFolder }
        let manager = FileManager.default
        let folder = root.resolvingSymlinksInPath().standardizedFileURL
        let home = manager.homeDirectoryForCurrentUser.resolvingSymlinksInPath()
        let excludedRoots = ["/", "/Users", "/System", "/Applications", "/Volumes", home.path]
        guard !excludedRoots.contains(folder.path),
              isSafeName(folder.lastPathComponent),
              let info = try? root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isHiddenKey]),
              info.isDirectory == true, info.isSymbolicLink != true, info.isHidden != true,
              manager.isReadableFile(atPath: folder.path) else {
            throw ScanError.invalidFolder
        }

        var index = Inventory()
        index.collect(in: folder)
        guard !index.technologies.isEmpty || !index.paths.isEmpty else {
            throw ScanError.noProjectFiles
        }
        return ProjectContext(name: folder.lastPathComponent, inventory: index)
    }

    /// Local suggestions for a draft the user can review. Never expand the model's summary.
    func relevantPaths(for request: String) -> [String] {
        // A separate preservation clause describes constraints, not another feature to edit.
        let clauses = request.prefix(2_048).split { "，,。；;！？!?\n".contains($0) }
        let query = clauses.filter { clause in
            clauses.count == 1 || !["保留", "保持不变", "不要改", "不要动", "不改动", "do not change", "keep existing"]
                .contains(where: clause.lowercased().contains)
        }.joined(separator: " ")
        let literal = Candidate.tokens(query)
        var terms = literal.subtracting(Candidate.noise)
        for (_, aliases) in Candidate.concepts where !literal.isDisjoint(with: aliases) {
            terms.formUnion(aliases)
        }
        guard !terms.isEmpty else { return [] }

        let frontend = query.contains("前端") || literal.contains("frontend")
        let ranked = candidates.compactMap { item -> (Int, Int, String)? in
            guard !frontend || item.isFrontend else { return nil }
            let hits = item.stem.intersection(terms)
            let inFolder = !item.folders.isDisjoint(with: terms)
            guard !hits.isEmpty || inFolder else { return nil }
            var score = hits.count * 6 + (inFolder ? 4 : 0)
            if !item.stem.isDisjoint(with: ["setting", "settings", "preferences"]) { score -= 1 }
            if hits.contains("selection") && !item.stem.isDisjoint(with: ["mouse", "capture", "icon"]) {
                score += 2
            }
            if !hits.isDisjoint(with: ["position", "placement", "anchor"]) { score += 3 }
            if item.isTest && !literal.contains("test") && !query.contains("测试") { score -= 3 }
            if query.contains(item.path) { score += 30 }
            return (-score, item.path.count, item.path)
        }
        return ranked.sorted(by: <).prefix(4).map(\.2)
    }

    private struct Candidate: Sendable {
        let path: String
        let stem: Set<String>
        let folders: Set<String>
        let isTest: Bool
        let isFrontend: Bool

        init(_ path: String) {
            self.path = path
            let parts = path.split(separator: "/")
            let file = (String(parts.last ?? "") as NSString)
            var features = Self.tokens(file.deletingPathExtension)
            // Starting a Mac app at login is unrelated to an account sign-in flow.
            if features.contains("launch") { features.remove("login") }
            stem = features
            // Keep module names intact. "SelectionCore" must not match every selection query.
            folders = Set(parts.dropLast().map { $0.lowercased().filter(\.isLetter) })
            isTest = folders.contains("tests") || !stem.isDisjoint(with: ["test", "tests", "spec"])
            isFrontend = ["tsx", "jsx", "ts", "js", "vue", "svelte", "html"].contains(file.pathExtension.lowercased())
        }

        static func tokens(_ text: String) -> Set<String> {
            let spaced = text.replacingOccurrences(
                of: #"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])"#,
                with: " ", options: .regularExpression
            )
            let words = spaced.lowercased().split { !$0.isASCII || !$0.isLetter }
            var result = Set(words.filter { $0.count >= 3 }.map(String.init))
            for (a, b) in zip(words, words.dropFirst()) {
                let pair = String(a) + b
                if ["signin", "login", "actionbar", "selectionicon", "autocomplete", "frontend", "hotkey"].contains(pair) {
                    result.insert(pair)
                }
            }
            for (phrases, aliases) in concepts where phrases.contains(where: text.contains) {
                result.insert(aliases[0])
            }
            return result
        }

        static let noise: Set<String> = [
            "add", "the", "for", "with", "and", "from", "fix", "update", "change", "new", "button",
            "mac", "macos", "swift", "src", "sources", "app", "page", "index", "view", "controller",
            "frontend", "front", "end", "test", "tests", "spec", "file", "tab", "tsx", "jsx", "vue"
        ]

        static let concepts: [([String], [String])] = [
            (["划词", "选词", "选中", "选区"], ["selection", "selected", "select"]),
            (["悬浮", "浮动", "浮窗"], ["floating", "popup", "popover", "selectionicon"]),
            (["菜单", "工具栏", "操作栏"], ["menu", "toolbar", "actionbar", "selectionicon"]),
            (["位置", "遮住", "遮挡", "摆放"], ["position", "placement", "anchor"]),
            (["补全", "续写"], ["completion", "complete", "autocomplete", "autocompletion", "suggestion", "suggestions"]),
            (["翻译"], ["translation", "translate", "translations"]),
            (["设置", "偏好"], ["settings", "setting", "preferences"]),
            (["快捷键"], ["shortcut", "shortcuts", "hotkey"]),
            (["历史", "记录库"], ["history"]),
            (["搜索", "检索", "搜寻"], ["search"]),
            (["登录", "登陆"], ["login", "signin", "auth", "authentication"]),
            (["提示词"], ["prompt"]),
            (["改写", "润色"], ["rewrite", "writing"])
        ]
    }

    private enum ScanError: LocalizedError {
        case invalidFolder, noProjectFiles

        var errorDescription: String? {
            switch self {
            case .invalidFolder: return "请选择一个可以读取的具体项目目录。"
            case .noProjectFiles: return "未找到可识别的项目文件，请选择更具体的源码目录。"
            }
        }
    }

    private static let skippedNames: Set<String> = [
        "desktop", "documents", "downloads", "library", "pictures", "movies", "music",
        "node_modules", "pods", "carthage", "vendor", "dependencies", "deriveddata",
        "dist", "build", "target", "out", "coverage", "venv", "env", "__pycache__",
        "site-packages", "xcuserdata", "userdata", "keychains", "keys", "certs",
        "private", "keystore", "keychain", "user data", "workspaces"
    ]

    private static func isSafeName(_ name: String) -> Bool {
        let lower = name.lowercased()
        guard !name.hasPrefix("."), name.utf8.count <= 96, !skippedNames.contains(lower),
              name.rangeOfCharacter(from: .controlCharacters) == nil,
              name.rangeOfCharacter(from: .newlines) == nil else { return false }
        let sensitive = ["password", "passwd", "token", "credential", "secret", "privatekey",
                         "private_key", "private-key", "api_key", "api-key", "apikey", "id_rsa",
                         "id_ed25519", "ghp_", "密钥", "密码", "私钥"]
        return !lower.hasPrefix("sk-") && !sensitive.contains(where: lower.contains)
            && name.range(of: #"[A-Za-z0-9]{32,}"#, options: .regularExpression) == nil
    }

    private struct Inventory {
        var technologies = Set<String>()
        var paths = Set<String>()
        var directories = Set<String>()
        var scripts = Set<String>()
        var remainingBytes = 196_608
        var remainingItems = 1_000

        private static let languages = [
            "swift": "Swift", "tsx": "TypeScript", "ts": "TypeScript", "jsx": "JavaScript",
            "js": "JavaScript", "vue": "Vue", "svelte": "Svelte", "py": "Python",
            "html": "HTML", "go": "Go", "rs": "Rust", "java": "Java", "kt": "Kotlin"
        ]

        // Inspect shallow directories first so large subtrees cannot hide the root manifest.
        mutating func collect(in root: URL) {
            let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey,
                                          .isAliasFileKey, .isHiddenKey, .isPackageKey]
            let manager = FileManager.default
            var folders = [root]
            for depth in 0...3 {
                var next = [URL]()
                for folder in folders {
                    guard let entries = manager.enumerator(
                        at: folder, includingPropertiesForKeys: keys, options: [.skipsSubdirectoryDescendants]
                    ) else { continue }
                    for case let url as URL in entries {
                        guard remainingItems > 0 else { return }
                        remainingItems -= 1
                        let name = url.lastPathComponent
                        guard isSafeName(name),
                              let info = try? url.resourceValues(forKeys: Set(keys)),
                              info.isHidden != true, info.isSymbolicLink != true, info.isAliasFile != true else {
                            continue
                        }
                        let ext = url.pathExtension.lowercased()
                        // The enumerator may canonicalize /var to /private/var independently of root.
                        let path = url.pathComponents.suffix(depth + 1).joined(separator: "/")
                        if info.isDirectory == true {
                            if ext == "xcodeproj" {
                                technologies.insert("Xcode")
                                paths.insert(path)
                            } else if depth < 3, info.isPackage != true {
                                next.append(url)
                            }
                        } else if info.isRegularFile == true {
                            inspect(url, path: path, ext: ext)
                        }
                    }
                }
                folders = next.sorted { $0.path < $1.path }
            }
        }

        private mutating func inspect(_ url: URL, path: String, ext: String) {
            let name = url.lastPathComponent
            switch name {
            case "package.json":
                technologies.insert("Node.js")
                if let data = readPrefix(url, limit: 49_152),
                   let package = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    for key in ["dependencies", "devDependencies"] {
                        guard let dependencies = package[key] as? [String: Any] else { continue }
                        let known = ["next": "Next.js", "react": "React", "vite": "Vite", "vue": "Vue",
                                     "nuxt": "Nuxt", "svelte": "Svelte", "electron": "Electron",
                                     "typescript": "TypeScript"]
                        for (dependency, label) in known where dependencies[dependency] != nil {
                            technologies.insert(label)
                        }
                    }
                    if let commands = package["scripts"] as? [String: Any] {
                        for key in commands.keys where isSafeName(key)
                            && key.range(of: #"^[a-zA-Z][a-zA-Z0-9:_-]{0,39}$"#, options: .regularExpression) != nil {
                            scripts.insert(key)
                        }
                    }
                }
            case "requirements.txt", "pyproject.toml", "Pipfile":
                technologies.insert("Python")
                if let data = readPrefix(url, limit: 32_768) {
                    let words = Set(String(decoding: data, as: UTF8.self).lowercased().split { !$0.isLetter })
                    for package in ["fastapi", "django", "flask", "torch", "tensorflow", "pytest"]
                        where words.contains(Substring(package)) {
                        technologies.insert(package)
                    }
                }
            case "Package.swift": technologies.formUnion(["Swift", "SwiftPM"])
            case "Cargo.toml": technologies.insert("Rust")
            case "go.mod": technologies.insert("Go")
            case "Dockerfile": technologies.insert("Docker")
            default:
                guard let language = Self.languages[ext] else { return }
                technologies.insert(language)
                if ext == "swift", !technologies.contains("SwiftUI"), let data = readPrefix(url, limit: 1_024),
                   String(decoding: data, as: UTF8.self).contains("import SwiftUI") {
                    technologies.insert("SwiftUI")
                }
            }
            if let slash = path.firstIndex(of: "/") { directories.insert(String(path[..<slash])) }
            paths.insert(path)
        }

        private mutating func readPrefix(_ file: URL, limit: Int) -> Data? {
            guard remainingBytes > 0, let handle = try? FileHandle(forReadingFrom: file) else { return nil }
            defer { try? handle.close() }
            guard let data = try? handle.read(upToCount: min(limit, remainingBytes)) else { return nil }
            remainingBytes -= data.count
            return data
        }

        var summary: String {
            var lines = ["技术栈 " + technologies.sorted().joined(separator: "、")]
            if !scripts.isEmpty { lines.append("脚本名 " + scripts.sorted().prefix(8).joined(separator: "、")) }
            if !directories.isEmpty {
                lines.append("主要目录 " + directories.sorted().prefix(8).joined(separator: "、"))
            }
            let examples = paths.map(Self.priority).sorted(by: <).prefix(12).map(\.2)
            lines.append("代表文件 " + examples.joined(separator: "、"))
            if remainingItems == 0 || remainingBytes == 0 { lines.append("扫描已达上限，仅展示部分信息。") }
            return String(lines.joined(separator: "\n").prefix(1_200))
        }

        private static func priority(_ path: String) -> (Int, Int, String) {
            let name = path.split(separator: "/").last?.lowercased() ?? ""
            let important = ["package.json", "pyproject.toml", "requirements.txt", "package.swift",
                             "main.py", "app.py", "main.swift", "appdelegate.swift", "app.vue",
                             "main.ts", "app.tsx", "app.jsx", "index.ts", "index.js", "page.tsx"]
            let entry = important.contains(name) || name.hasSuffix("app.swift") || name.hasSuffix(".xcodeproj")
            return (entry ? 0 : 1, path.count, path)
        }
    }
}
