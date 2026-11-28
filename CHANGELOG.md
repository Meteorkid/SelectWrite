# Changelog

## 0.4.8 — 2026-11-29

修复启动自动终止；版本 `0.4.8 / build 13`。保留 0.4.7 的 OCR 多栏/表格版面。

- 0.4.6 的 `hasFinishedLaunching` 直接放行 AppKit automatic termination，导致无普通窗口的菜单栏 App 在启动后约 0.2 秒自动退出；0.4.8 改为仅在显式退出请求或存在可见应用窗口时放行。
- `NSStatusBarWindow`（约 34×33）不再被当作可见应用窗口；Sparkle 更新窗口、设置窗口等才计入。
- 菜单“退出”设置 `explicitTerminationRequested`；AppleEvent 退出通过 `NSAppleEventManager.currentAppleEvent` 识别；XCTest 宿主继续始终取消。
- 全量 72 tests、0 failures，`xcodebuild analyze` 通过；0.4.8 App 启动后持续运行超过 10 秒，automatic termination 返回 `NSTerminateCancel`，AppleEvent quit 正常返回 `NSTerminateNow`。
- 0.4.6/0.4.7 无法可靠自动更新，需手动下载 0.4.8 覆盖。

## 0.4.7 — 2026-11-29

OCR 多栏与表格版面；版本 `0.4.7 / build 12`。界面、快捷键和数据格式不变。

- `OCRTextLayout` 从单条双栏 gutter 扩展为全部垂直空白带，支持 3 栏及更多文章分栏；全宽标题/页脚/分节标题继续作为分段边界，段内按栏从左到右读取。
- 新增规则表格重建：连续至少 3 行、每行至少 2 个单元格且左边缘跨行对齐时，按行输出并用制表符分隔单元格；表格前后的标题/正文仍按段落重建。
- 通过单元格宽度与所在列宽度的比值区分表格和文章分栏，避免把普通双栏文章误判为表格。
- 新增 4 个 OCR 版面测试（三栏、4×3 表格、标题+表格、2 列表格）；全量 71 tests 通过，`xcodebuild analyze` 通过。
- 用合成 1600×1000 页面走真实 Vision 链路验证三栏阅读顺序和表格制表符输出。

## 0.4.6 — 2026-11-29

启动退出边界修复；版本 `0.4.6 / build 11`。不改变界面、快捷键或数据格式。

- 退出保护从“进程启动满 3 秒”改为明确的 `hasFinishedLaunching` 状态：`applicationDidFinishLaunching` 完成前继续取消 SwiftUI 场景初始化退出请求，完成后菜单、系统注销和 Sparkle 安装请求立即允许退出。
- 解决 Sparkle 安装请求落在启动后 3 秒内时被 `ApplicationTerminationPolicy` 取消、安装窗口停在 “Updating” 的边界。
- XCTest 宿主仍始终取消退出；`ApplicationTerminationTests` 更新为 4 个用例，全量 67 tests 通过，`xcodebuild analyze` 通过。
- 0.4.5 及更早版本升级到 0.4.6 时仍走旧计时器；启动状态修复从 0.4.6 起对后续更新生效。

## 0.4.5 — 2026-11-29

品牌图标版本；版本 `0.4.5 / build 10`。功能、快捷键、数据格式和默认设置均未改变。

- 主 App 新增 `Support/Assets.xcassets/AppIcon.appiconset`，完整覆盖 16–1024 像素的 10 个 macOS 图标槽位；图标沿用蓝色渐变与白色“译”字形，包含细描边和轻微投影。
- `CFBundleIconName` 指向 `AppIcon`，构建生成 `AppIcon.icns` 与 `Assets.car`；Safari 容器 App 同步生成同一套图标。
- 图标由 `scripts/generate-app-icon.swift` 用 AppKit 绘制，不依赖外部图片素材；小尺寸减少玻璃层以保持对比度。
- 66 个 XCTest 全部通过，`xcodebuild analyze` 通过；图标预览见 `docs/screenshots/app-icon.png`。

## 0.4.4 — 2026-11-28

剪贴板降级的键盘布局兼容性修复；版本 `0.4.4 / build 9`。本版不改变界面、设置或默认快捷键。

- 剪贴板降级不再固定发送 ANSI `C` 键码。复制前用 `TISCopyCurrentKeyboardLayoutInputSource` 读取当前键盘布局，并用 `UCKeyTranslate` 找到产生字符 `c` 的虚拟键码；Dvorak 等非 QWERTY 布局不再因物理键位不同而复制不到选区。
- 布局没有暴露 Unicode 键位表或找不到 `c` 时回退 `kVK_ANSI_C`，QWERTY 行为保持不变。
- 新增 4 个键盘布局单元测试；当前 66 个 XCTest 全部通过，`xcodebuild analyze` 通过。
- 当前测试机只安装 ABC 布局；Dvorak 的真实切换未在本机复现，当前布局解析路径在 ABC 上验证，纯映射逻辑由测试锁定。

## 0.4.3 — 2026-11-28

0.4.2 发布后的可靠性、隐私与账户隔离修复；版本 `0.4.3 / build 8`。本版不改变基本交互，集中收进 `main` 上的 79 个提交：

- 允许运行中的 App 正常退出（菜单、系统注销、Sparkle 安装）；忽略 SwiftUI 场景初始化期间的退出请求，避免启动后立即退出；XCTest 宿主继续阻止测试期间的退出事件。
- 账户切换时先保存旧账户的文档上下文，避免防抖写入被取消而丢字；历史页的收藏/删除回调不再用旧账户数据覆盖新账户。
- OCR 截图进程的启动与取消改为原子操作，取消不再可能遗留交互截图浮层；清空文档上下文增加确认，且锁定账户时明确警告原文件会被永久删除。
- 浏览器扩展的页面选区会映射回 Chrome/Edge/Safari 的 bundle ID，按 App 排除终于对扩展入口生效。
- 系统翻译降级结果不再写入模型缓存；语境解释写入历史失败会在面板可见；菜单栏快捷键文案与权限状态实时刷新。
- 术语表限制为 64 条并拒绝重复原文；新增浏览器 bundle 映射测试，当前 59 个 XCTest 全部通过。
- 修正私网判定：`127.0.0.1.example.com`、`10.example.com` 这类域名不再被误当成回环/内网 IP；只有真正的私有 IPv4 字面量才允许 HTTP，防止 API Key 被明文发往公网。
- OCR 版面识别支持文章式双栏：先识别全宽标题/页脚/分节标题，再按左栏、右栏顺序输出，避免同一视觉行的左右栏文字被拼成一句；单栏和表格仍走原布局逻辑。新增 4 个双栏/分节/单栏回归测试。
- 系统翻译的重试改为观察请求 token 并重建 `TranslationSession.Configuration`；即使 `needsSystemTranslation` 仍为真，也会真正启动新会话，而不是复用上一次请求。
- 历史 SQLite 文件损坏时不再让历史功能永久卡死：先把原库及 `-wal`/`-shm` 备份为 `history.corrupt-yyyyMMdd-HHmmss-<uuid>.sqlite3`（0600），再重建空库；设置页会显示备份路径，提示可用恢复工具找回。新增损坏库恢复测试。
- 历史 JSONL/CSV 导出改为逐条流式写入临时文件，再原子替换目标文件；超长历史不再把全部记录和整段字符串同时留在内存里，导出文件固定为 0600。
- 历史页也显示数据库恢复备份提示，不再只有设置页能看到；JSONL 导出使用真正的 `.jsonl` 类型，避免保存面板追加 `.json` 后缀。
- 离线英汉词库改为启动时后台预加载并加锁；首次单词查词不再在主线程解析整份 TSV，预加载期间的极短窗口会跳过离线词库而不是卡住 UI。
- `TranslationPipeline` 的词库/系统词典查找移到后台任务，翻译路由改为异步；冷启动首次查词或系统词典响应慢时，面板与输入窗口不再同步卡住。
- API Key 改为按需读取：词典与缓存命中不再预读钥匙串，只有真正走模型或点击“语境解释”时才访问 Keychain；首次查词不会因未使用的 API Key 弹出钥匙串授权。
- 本地 0.4.2 → 0.4.3 测试包已实机跑通 Sparkle 完整链路：自动检查、EdDSA 校验、下载、替换 App、重启动；启动退出保护没有阻塞安装终止请求。记录见 `docs/qa-sparkle-update-2026-11-28.md`。

## 0.4.2 — 2026-11-27

阅读控制、隐私存储与 URL 调用边界；版本 `0.4.2 / build 7`。

### 翻译与阅读

- 新增译文风格：自然、忠实、学术、技术、简洁；风格指令进入 system prompt，并纳入缓存键。
- 新增术语表：原文术语与指定译法成对保存，只对有效条目生成 `<glossary>` 块；术语表变化会使缓存失效。
- 长文档上下文不再盲目截头：优先保留选区首次出现位置附近的窗口，按行边界收尾；找不到选区时回退到开头。
- 设置页新增「翻译风格」「术语表」「选中后立即翻译」「按 App 排除」，上下文页新增「从 PDF 导入」（PDFKit 提取，扫描件提示改用 OCR）。

### 体验

- 鼠标划词可选跳过浮标、直接翻译；默认关闭，避免默认产生模型调用。
- 可按 App 的 bundle ID 排除取词；排除后不显示浮标，快捷键会明确提示。
- 首次引导新增辅助功能/屏幕录制授权卡，可现场请求屏幕录制并刷新状态；不授权仍可用剪贴板、输入翻译和浏览器扩展。

### 工程与隐私

- 文档上下文改为 AES-GCM 加密文件，密钥在 Keychain；首次读取旧明文 `.txt` 自动迁移并删除旧文件；写入后 0600。
- 历史 SQLite 改为字段级 AES-GCM：原文、译文、上下文、App 名与 bundle ID 加密，账户、时间、语言等查询字段保持明文；旧明文行与半迁移行首次读取时原地修复；`char_count` 自动回填；文件权限 0600；历史搜索改为解密后内存过滤。
- `Application Support/SelectionTranslator` 目录收紧为 0700，`profiles.json` 写入后设为 0600；避免账户名等旁路数据被同机其他用户读取。
- URL Scheme 外部调用增加 20,000 字符上限与每分钟 60 次限流；通过 Apple Event 原始地址解析调用方 bundle ID，并校验其代码签名证书；只接受 Safari/Chrome/Edge/Firefox、Finder、快捷指令与自动化调用，无法验证来源时拒绝。
- 新增 `AdvancedFeatureTests`（设置迁移、提示词、长文裁剪、URL 限流、加密迁移）与 `HistoryStoreTests` 加密/迁移用例；测试密钥可注入，避免 Keychain 弹窗拖慢 CI。
- 新增 `SelectionTranslatorUITests` 冒烟测试 target 与独立 scheme（首启授权卡、设置页翻译/上下文控件）；默认 XCTest 仍只跑单元测试，UI 测试需系统 UI Automation 权限。
- 新增 GitHub Actions `CI`：XcodeGen 生成、Debug 构建、单元 XCTest。

### 发布

- 版本提升到 `0.4.2 / build 7`；Chrome、Safari 扩展 manifest 同步为 `0.4.2`。
- 44 个 XCTest 全部通过；新增半迁移、URL 签名策略测试。
- `SelectionTranslatorUITests` 独立 scheme 已加入，但运行仍依赖本机 UI Automation 授权，未计入本次发布验收。

## 0.4.1 — 2026-11-27

这一版把 `0.4.0` 之后的取词/OCR 硬化收进正式包，并补齐许可证、Sparkle 自动更新、隐私说明和首启引导。

### 许可证与发布

- 许可证改为 Apache License 2.0，新增 `LICENSE`；`NOTICE` 补项目与 Sparkle/ECDICT 第三方声明。
- `LICENSE`、`PRIVACY.md`、`NOTICE.md` 随 App 打包到 `Contents/Resources`，源码包同步包含。
- 版本提升到 `0.4.1 / build 6`；浏览器扩展 manifest 同步到 `0.4.1`。
- `scripts/build.sh` 指定 SPM checkout 路径并使用 deep codesign；`scripts/notarize.sh` 增加 Sparkle 嵌套组件重签顺序。

### Sparkle 自动更新

- 更新检查从轻量 JSON 切换为 Sparkle 2：SPM 引入 `Sparkle`，target 依赖 `package: Sparkle`。
- `Info.plist` 写入 `SUFeedURL`、`SUPublicEDKey`、`SUEnableAutomaticChecks=true`、`SUScheduledCheckInterval=86400`、`SUAllowsAutomaticUpdates=false`。
- 新增 `SparkleUpdater`：`SPUStandardUpdaterController` 管理更新，支持 gentle scheduled reminders；设置页和菜单栏都可手动检查。
- 删除旧 `UpdateChecker`、`updateFeedURL`、`checkForUpdatesOnLaunch` 与其测试；不再保留 JSON fallback。
- 新增已签名的 `appcast.xml` 与 `scripts/appcast.sh`：生成条目、逐条注入 EdDSA 签名、签名 feed 并校验。
- 私钥只保存在本机 `~/Library/Application Support/SelectionTranslator/Sparkle/ed25519.key`（0600），不进入仓库。

### 隐私与首次启动

- 新增 `PRIVACY.md`：本机 SQLite/JSON/上下文文件、UserDefaults、Keychain 的用途；主动翻译、系统翻译、AnkiConnect、Sparkle 检查四类联网时机；剪贴板/截图/权限边界。
- 首启页新增三张卡：**不会误取、不会丢上下文、不会打断截图**；底部有隐私说明和「开始使用」。
- 新增 `OnboardingState`，以 `SelectionTranslator.onboardingCompleted.v1` 记录；已有设置的老用户自动跳过，不打断升级；设置页可「重新查看首次引导」。
- 设置页「数据与权限」新增「更新」「隐私与引导」区块。

### 取词可靠性

- Chrome/Electron 切前台时预启用 AX 树；Chromium 原生取词补上 AX text marker 上下文。
- AX 调用增加 0.20s 超时；Chromium 聚焦元素 bounded fallback；安全输入与密码字段 fail closed。
- system-wide 焦点回退校验前台 PID；鼠标划词增加焦点元素 bounds + 20pt 容差校验。
- 剪贴板降级改为目标 PID + `changeCount` + 快照恢复；文件复制不当作选中文字；截图工具浮层期间跳过；并发触发串行化。
- 取词增加 `AXSelectedTextMarkerRange` 兜底；无普通 selected range 时用选中文本反查全文范围恢复上下文。

### OCR 与上下文

- OCR 增加语言自动检测、同行碎片合并和段落间距重建。
- OCR 低置信度多 pass：灰度/对比度/锐化增强、深色反色兜底、按置信度/字符数/行数评分。
- OCR 段落拼接：英文/中文续行合并，列表项和明显行距保留换行，段落间距保留空行。
- 整篇文章上下文按账户保存，划词、剪贴板、输入和浏览器入口都会带上。

### 测试与文档

- XCTest 共 **33 个，0 failures**；覆盖 URL 解析、设置迁移、Prompt、缓存 key、首启标记、History/CSV、OCR 版面/段落/多 pass、鼠标点校验、截图浮层检测、marker 范围反查。
- 新增 `docs/release-notes-0.4.1.md`，README 重写版本、下载、更新、隐私与已知边界。
- 细节见 `docs/open-source-capture-ocr-review.md`。

## 0.4.0 — 2026-11-26

- 新增可切换的「液态玻璃」主题；原生主题仍是默认，旧设置自动回退原生。
- 覆盖设置五个 tab、翻译浮窗、输入翻译、历史/生词本、错误与权限提示。
- macOS 26 浮窗使用系统 `glassEffect`；旧系统使用半透明材质和高光描边的 fallback。
- 新增外观持久化、迁移回退和 round-trip 测试；XCTest 共 13 个。
- 浏览器扩展版本同步到 0.4.0。
- 更新 UI 设计记录、液态玻璃设计记录、README 和设置页截图。

## 0.3.1 — 2026-11-26

- Chrome/Safari 浏览器扩展、URL Scheme、悬浮取词、轻量更新检查。
- 屏幕录制授权入口、交互式 OCR、CSV/History 回归、Safari Web Extension。
- 完成 macOS 原生视觉重做与 12 个 XCTest。

## 0.3.0

- 上下文优先翻译链、离线词典、历史与生词本、多账户、Anki 导出和本地模型接入。
