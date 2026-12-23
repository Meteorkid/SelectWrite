# 开源同类项目学习记录（50 轮）

日期：2026-12-22  
范围：macOS 划词翻译 / 取词 / OCR / 权限引导 / 浮窗与图标 / 本地优先数据  
方法：用已登录的 GitHub 检索跑了 50 轮查询（每轮取星标最高的 4 个仓库，读取前 2 个仓库 README），并对 26 个已知高相关项目做定向补充阅读。只参考交互与实现思路，不复制 GPL 源码。

## 这次最关键的三个发现

1. **当前系统是 macOS 27.3，权限列表已经不再接受拖入应用。**  
   `PermissionPilot` 记录了 27.3 的变化：原「设备控制和数据访问」拆为「系统与 App 保护覆盖」和「无障碍」，新流程改为在列表里用「＋」选择应用；旧版才保留拖入。实测本机 `Privacy_Accessibility` 深链打开的是「系统与 App 保护覆盖」，底部只有 `＋ / −`。这解释了为什么 1.0.2 的“拖拽图标”在更新后不好用：不是图标画得不好，而是整个拖放动作在新系统上不再被接受。  
   **落地：** 增加 `PermissionGrantPolicy`，27.3+ 显示“点左下角「＋」选择本应用”的卡片；旧系统保留拖拽卡片。`PermissionHelper`、`PermissionGuide`、设置页和 OCR 提示都按系统给出不同文案。

2. **权限浮窗应该贴着“系统设置”窗口，而不是固定屏幕角落。**  
   `fcjr/PermissionGuide` 的做法是打开正确面板后把带应用图标的浮窗停靠在列表旁边，并实时监听授权结果；`PermissionPilot` 则强调返回应用时自动复查。  
   **落地：** `PermissionAssistant` 用 `CGWindowListCopyWindowInfo`（不需要屏幕录制权限）读取系统设置窗口位置，通过 `PermissionPanelPlacement` 停靠在其左侧或右侧；打开后短时间内跟随窗口位置，系统设置激活时也会重新贴靠。授权状态查询保留 60 秒轮询，同时增加 `didBecomeActive`、`DistributedNotificationCenter("com.apple.accessibility.api")` 与系统设置激活通知，授权后置顶窗立即变绿。

3. **TCC 授权跟代码签名绑定，Ad Hoc 每次更新都会把授权打回未授权。**  
   `PermissionPilot` 的 FAQ 明确写了“签名变化会让权限重置”；本机 TCC 数据库也证实 1.0.2 的授权记录绑定的是 Ad Hoc CDHash。  
   **落地：** 本机构建继续优先使用 `Apple Development` 证书签名（`scripts/build.sh` 已有逻辑，1.0.3 的安装包用该证书重签，后续同证书更新不会再丢授权）。注意：从 Ad Hoc 切到开发证书后需要一次性重新授权，之后保持稳定。

## 50 轮记录

| 轮 | 检索主题 | 主要参考 | 学到的点 | 决定 |
| --- | --- | --- | --- | --- |
| 1 | 划词翻译菜单弹窗 | `NeoGenDev/slovo`、`ethantiv/glosso` | 选词后在选区旁出现轻量气泡；支持自定义触发键 | 已有选区旁定位；不新增第二套触发键 |
| 2 | 悬停词典 / Accessibility | `tisfeng/Easydict`、`xiaoyifang/goldendict-ng` | 取词要按 App 做探测和降级；悬停触发要有延迟避免误触 | 已有 Control 悬停 + 三级 AX 探测，保持 |
| 3 | 截图 OCR 翻译 | `beyondtranslate/beyondtranslate`、`screenTranslate` | OCR 与翻译解耦；选区截图要给出明确结果落点 | 已有截图 OCR 与剪贴板 OCR，不改管线 |
| 4 | Swift 翻译 App | `franklioxygen/v2s`、`crismakes/Seven` | 原生菜单栏工具要克制，主流程只保留最常用动作 | 保持单窗口 + 浮窗的轻结构 |
| 5 | 菜单栏翻译/词典 | `tisfeng/Easydict`、`p0deje/Maccy` | 菜单栏常驻、面板不抢焦点是高频翻译工具的基础体验 | 已有 `nonactivatingPanel`，保留 |
| 6 | SwiftUI 浮动面板 | `p0deje/Maccy`、`slovo` | 浮窗默认不激活应用；点击外部关闭；固定按钮可让浮窗常驻 | 已有失焦即收；固定按钮列入后续（本轮不动交互模型） |
| 7 | 权限引导 | `arpitagarwal1301/PermissionPilot`、`fcjr/PermissionGuide` | 权限状态要实时复查；按系统版本给不同授权步骤 | **采纳：OS 27.3 加号引导 + 实时复查** |
| 8 | 拖应用进系统设置 | `fcjr/PermissionGuide` | 授权小窗停靠在设置窗口旁，图标用真实 App 图标 | **采纳：停靠 + 真实图标卡片** |
| 9 | 屏幕录制权限引导 | `PermissionPilot`、`PangMo5/SwiftyCrow` | 27.3 起 Screen Recording 列表同样不接受拖入，用「＋」 | **采纳：同一策略覆盖两项权限** |
| 10 | 首次启动向导 | `PermissionPilot`、`OpenWhispr/openwhispr` | 向导只保留必要步骤，状态用一句话说明，不做复杂分页 | 现有 3 步向导保留，只更新文案 |
| 11 | 选区操作条 | `doyuli/sotto`、`crismakes/Seven` | 划词后先给操作栏再决定翻译/改写；支持折叠、重试、固定 | 已有操作栏与分组；不扩动作数量 |
| 12 | 选中文本操作栏 | `doyuli/sotto`、`tisfeng/SelectedTextKit` | 操作名要短、动词优先；失败要能重试 | 已有，保持 |
| 13 | AX 取词 | `tisfeng/SelectedTextKit`、`Easydict` | 多级回退：AX → 菜单动作 → Cmd+C（并保护剪贴板） | 已有 AX + 剪贴板降级；菜单动作列后续 |
| 14 | 悬停查词 | `Easydict`、`goldendict-ng` | 悬停图标不要遮住文字，优先按词框而不是鼠标点定位 | **采纳：图标居中于选区并复用 `PanelPlacement`** |
| 15 | Vision OCR 版面 | `SwiftyCrow`、`macOCR` | OCR 结果按阅读顺序合并；本地优先 | 已有 Vision 管线，不改 |
| 16 | 不可见浮窗 | `calmlyapp/mac-invisible-overlay` | 隐藏于截屏的窗口容易被用于绕过用户知情 | **不采纳：隐私风险** |
| 17 | 非激活面板 | `Maccy`、`slovo` | 浮窗面板不能抢走源 App 焦点，否则选区会丢 | 已有，保持 |
| 18 | 菜单栏设置与引导 | `exelban/stats`、`jordanbaird/Ice` | 菜单栏 App 的权限与引导放在设置内侧栏清晰位置 | 现有设置 Tab 保留 |
| 19 | `NSDraggingItem` | `fcjr/PermissionGuide` | 拖拽预览用应用图标 + 名称，起拖阈值要宽容 | **采纳：4pt 阈值 + 卡片预览（旧系统）** |
| 20 | 拖入权限列表 | `PermissionGuide`、`PermissionPilot` | 新版列表不接受 drop 时要明确切到「＋」路径 | **采纳：OS 版本分支** |
| 21 | 权限状态轮询 | `PermissionPilot` | 回到应用自动复查；等待期间要给微反馈 | **采纳：等待指示 + 监听通知** |
| 22 | TCC / Accessibility 检查 | `PermissionPilot` | 状态返回值不等于能力可用；签名变化会重置授权 | **采纳：本机构建用稳定证书 + 授权后提示核对控制范围** |
| 23 | 屏幕录制检测 | `PermissionPilot`、`SwiftyCrow` | 检测与请求分开；失败时给替代入口 | 已有剪贴板翻译兜底 |
| 24 | 开机自启 | `sindresorhus/LaunchAtLogin-Modern` | 用系统 API 做登录项，不写 LaunchAgent 文件 | 若后续做自启，优先此方案 |
| 25 | 快捷键录制 | `sindresorhus/KeyboardShortcuts`、`soffes/HotKey` | 录制 UI 与注册解耦；冲突要可见 | 已有快捷键设置，保持 |
| 26 | 菜单栏图标动效 | `Stats`、`Ice`、`MrKai77/Loop` | 菜单栏图标保持静态；动效只用于临时状态 | 不新增常驻动画 |
| 27 | 弹出面板定位 | `Maccy`、`Panels`（已归档/不可用） | 面板靠近选区/指针，留安全边距 | 已有 `PanelPlacement` |
| 28 | 屏幕边缘定位 | 自研 `PanelPlacement` + `Loop` | 多显示器边缘要翻转并夹紧 | 已有，补了浮标测试 |
| 29 | 多显示器 | `Rectangle`、`Loop`、`AltTab` | 用指针所在屏幕的 `visibleFrame`，不要用主屏 | 已有 |
| 30 | AX 文本替换 | `SelectedTextKit`、`Easydict` | 替换后恢复剪贴板；只读文本降级为复制 | 已有 |
| 31 | 剪贴板兜底 | `SelectedTextKit` | 备份/恢复剪贴板时要带类型与变更计数 | 已有独立测试，保持 |
| 32 | 历史 SQLite | `ThreadVault`、`Easydict` | 本地历史要可检索、可导出；账户隔离 | 已有 SQLite + 盲索引 |
| 33 | 加密检索 | `ThreadVault` | 有的项目明文 FTS 换检索便利；我们的盲索引隐私更强 | **保留现方案**（已做加密盲索引） |
| 34 | 更新框架 | `sparkle-project/Sparkle` | 更新校验签名、支持频道和回滚 | 暂不整套接入，保留轻量检查 |
| 35 | 更新提示 UI | `Sparkle`、`Rectangle` | 更新提示给出明确版本号、下载动作 | 已有 |
| 36 | 试用与激活 | 本机 1.0.2 许可证模块 | 试用状态与本地数据分离，不因到期删数据 | 已满足 |
| 37 | 离线词典 | `sotto`、`goldendict-ng`、`Easydict` | 本地词库先出结果，在线模型按需补充 | 已有系统词典 + ECDICT |
| 38 | macOS 系统词典 | `Easydict` | 系统词典作为无网快路径 | 已实现 |
| 39 | 语言自动检测 | `slovo`、`transee`、`Seven` | 自动判断源语言，并提供一键换向 | 已有语言检测；换向按钮保留 |
| 40 | OCR 选区 | `SwiftyCrow`、`screenTranslate`、`macOCR` | 框选时给暗色遮罩与尺寸提示；Escape 取消 | 已有选区浮层，不改 |
| 41 | 全局快捷键 | `soffes/HotKey` | 全局热键注册与 UI 分离，失败要提示冲突 | 已有 Carbon 热键注册，保持 |
| 42 | 修饰键监听 | 无高信号仓库；参考本机 `HoverWordMonitor` | 修饰键状态用 flagsChanged + 鼠标移动，避免全局 event tap | 现有方案更轻，保持 |
| 43 | Event Tap | `PermissionPilot` | 需要完整控制权限时，仅授权个别 App 会导致 tap 收不到事件 | 保持 AX + NSEvent 方案；提示用户检查“控制所有 App” |
| 44 | 指针旁浮标 | `slovo`、`sotto` | 浮标围绕选区/指针出现，不抢焦点；悬停有反馈 | **采纳：品牌图标 + 悬停放大 + 居中定位** |
| 45 | 通知权限 | 无高信号仓库 | 翻译工具不应滥发系统通知 | 不引入通知 |
| 46 | 本地优先隐私 | `OpenWhispr`、`macparakeet`、`ThreadVault` | 本地模型、无遥测、密钥进钥匙串是共同卖点 | 已满足 |
| 47 | 玻璃材质 | `crismakes/Seven`、本机 `STTheme` | 玻璃材质只做容器背景，正文对比度优先 | 保持现有主题 |
| 48 | 设置窗口 | `sindresorhus/Settings`、`Preferences` | 设置分 Tab、窄窗口不横向滚动 | 已拆分 Tab |
| 49 | 无障碍标签 | `PermissionPilot`、本机 UI 审计 | 拖拽卡片、浮标、选择卡片要有 VoiceOver 标签 | **采纳：补 `accessibilityLabel/Identifier`** |
| 50 | 开源翻译替代品 | `beyondtranslate`（新版闭源）、`pot-app`、`sotto`、`Seven`、`GlanceTranslate` | 差异化在上下文与本地优先，不在堆翻译源 | 保持现有定位；不扩服务列表 |

## 本轮采纳并落地的改动

| 改动 | 文件 | 验证 |
| --- | --- | --- |
| macOS 27.3 起显示「＋」选择应用，旧系统保留拖拽卡片 | `PermissionGrantPolicy.swift`、`PermissionGuide.swift`、`ApplicationDragSource.swift` | `PermissionGrantPolicyTests` 3 项 + 截图验收 |
| 授权浮窗停靠系统设置窗口旁（左/右自适应、多屏夹紧） | `PermissionPanelPlacement.swift`、`PermissionGuide.swift` | `PermissionPanelPlacementTests` 5 项 + 实机截图 |
| 授权状态实时更新与等待指示 | `PermissionGuide.swift` | 实机截图 + 手动/自动复查逻辑 |
| 旧系统拖拽图标升级：真实 App 图标、带名称的拖拽预览、悬停/拖动状态、语音标签 | `ApplicationDragSource.swift` | `ApplicationDragSourceTests` 5 项（含预览尺寸） |
| 浮标改用品牌图标、悬停放大、居中于选区并选更宽的一侧 | `SelectionIconController.swift`、`PanelPlacement.swift` | `PanelPlacementTests` 10 项 |
| 权限提示文案按系统调整 | `TranslationPanelView.swift`、`SettingsWritingTab.swift`、`AppState.swift` | 编译 + 164 项 XCTest |

## 明确不学的部分

- 不以“不可见浮窗”绕过用户截屏知情权（第 16 轮）。
- 不把 20+ 翻译服务或多引擎并排塞进当前轻量架构（Easydict 的体量不适合照搬）。
- 不为了权限引导做“全屏压暗/高亮系统设置”的注入式覆盖层：需要额外窗口层级与屏幕坐标假设，且会干扰系统设置本身；停靠小窗 + 文字步骤已经解决主要问题。
- 不引入第三方运行时依赖；新增逻辑仍只使用 AppKit / SwiftUI / Foundation。

## 验证命令

```bash
xcodegen generate
xcodebuild test -project SelectionTranslator.xcodeproj -scheme SelectionTranslator \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath /tmp/SelectWrite-DD
```

结果：164 tests，0 failures。