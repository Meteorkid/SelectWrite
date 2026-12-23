# 划词智写 SelectWrite 1.0.4

2026 年 12 月 22 日 · 构建号 21 · Apple Silicon · macOS 14 及以上

## 常用功能开关

「设置 → AI 助手 → 常用功能」新增三个开关：

- **阅读动作**：控制划词操作栏里的「阅读」分组（术语解释、论文精读）。
- **写作动作**：控制划词操作栏里的「写作」分组（润色、改写）。
- **编程与 Codex 任务**：关闭后同时隐藏菜单栏的「生成 Codex 任务…」、划词操作栏的「Codex 任务」和「编程」分组（优化提示词、需求补全、验收条件），并隐藏「项目上下文」与「Tab 补全」设置、停用 Tab 补全。已经打开的项目选择和 Tab 补全配置不会删除，重新打开开关即可恢复。

「划词后显示操作栏」总开关与翻译、悬停查词不受这些开关影响。关闭全部 AI 动作后，划词浮标仍然保留，可直接翻译。

## 验证

- 新增 `FeatureVisibilityTests`：旧版设置迁移默认全部显示、开关持久化、分组过滤与自定义动作保留，共 4 项。
- `xcodebuild test`：168 项 XCTest 全部通过。
- 本版沿用 1.0.3 的 Apple Development 证书，若你已在 1.0.3 上完成授权，升级后无需重新授权；仍使用 1.0.2 或更早版本的用户请按 1.0.3 的说明重新授权并允许一次钥匙串访问。

## 安装

退出旧版后，用 `SelectWrite-1.0.4.zip` 解压替换「应用程序」中的 `SelectionTranslator.app`。本版未经 Apple 公证。

[使用与构建说明](https://github.com/Meteorkid/SelectWrite#readme) · [隐私说明](https://github.com/Meteorkid/SelectWrite/blob/main/PRIVACY.md) · [反馈问题](https://github.com/Meteorkid/SelectWrite/issues)