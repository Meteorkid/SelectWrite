# SelectionTranslator 0.4.9

`0.4.9 / build 15` 新增“按住 Control 悬停取词”，并汇总本周期已完成的浮窗定位、登录项、设置拆分与加密搜索改动。

## 按住 Control 悬停取词

不需要先选中文本：按住 Control，把鼠标停在一个单词上约 0.45 秒，词旁会出现“译”图标；点击图标或继续悬停 550ms 才开始翻译。取词过程只读 Accessibility，不点击、不复制、不改变选区或剪贴板。

为避免把普通 Control 快捷键变成频繁查词：

- 鼠标移动超过 3pt 或松开 Control 会取消待触发的取词；
- 鼠标按键按下时不触发；
- 鼠标移向已显示的“译”图标时不会把图标本身当成新目标；
- 在终端、密码框、1Password 等敏感 App 中直接跳过；
- 设置里可单独开关，不要求同时开启“鼠标划词后显示查询图标”。

## 跨 App 取词探测

macOS 没有统一的“屏幕坐标下的单词”API，0.4.9 对命中元素及其最多 6 层父元素做三层探测：

1. WebKit/Chromium text marker：`AXTextMarkerForPosition` → 左/右词 range → 词文本 + `AXBoundsForTextMarkerRange`；
2. 原生文本视图：`AXRangeForPosition` → `AXStringForRange` / 元素全文 → `WordBoundary` 扩展为单词 → `AXBoundsForRange`；
3. 文本布局回退：枚举 `AXValue` 中的单词，逐个比较 `AXBoundsForRange`，限制 20,000 字符、400 个词、0.20 秒。

实测结果：

- Safari：text marker 取到 `domain`，上下文为 example.com 段落；
- Chrome：布局回退取到 `permission` / `This`；
- TextEdit：原生 range 取到 `quick`；
- Preview：PDF 布局回退取到 `seven`。

兼容性防护：

- Chrome 对任意点返回成功的零长度 `AXRangeForPosition`，且拿不到 bounds 时必须拒绝，否则会把段首词误当成命中；
- Preview 返回 `location:0 length:9223372036854775671` 这类无效超长 range，直接按长度上限拒绝；
- 所有词框必须包含鼠标点，空白处不会取邻近词。

## 单词边界与图标

- `WordBoundary` 按 UTF-16 偏移扩展，支持撇号、连字符复合词（如 `state-of-the-art`）、CJK 连续文本回退；最大词长 80；行尾插入点最多回退 8 个 UTF-16 单元。
- 悬停取词把词框写入 `CaptureResult.selectionBounds`，图标优先放在词下方，空间不足时翻到上方；仍保持 4.5 秒自动消失与 550ms 悬停翻译。

## 权限

首次启用“鼠标划词”或“按住 Control 悬停取词”时，App 会主动调用一次系统辅助功能授权提示；如果之前拒绝过，可到系统设置 → 隐私与安全性 → 辅助功能里重新勾选。用 Apple Development 证书签名后，TCC 授权不再因每次 ad hoc 重建而失效。

## 崩溃修复

0.4.8 的剪贴板降级在 `Task.detached` 后台线程调用 `TISCopyCurrentKeyboardLayoutInputSource` / `TISGetInputSourceProperty` 解析 `c` 键，Text Input Source 服务断言主队列，触发 `EXC_BREAKPOINT` / SIGTRAP。现在由 `SelectionCaptureService` 在主线程解析键码，再把 `CGKeyCode` 传入后台复制路径；后台线程不再访问 TIS。

## 验证

- 全量 **91 tests, 0 failures**，`xcodebuild analyze` 通过；
- `SelectionProbe` 在 Safari、Chrome、TextEdit、Preview 上均成功取词；
- `0.4.9 / build 15` Release 构建使用 Apple Development 签名，安装到 `/Applications` 后可正常启动、打开设置；辅助功能真实授权需用户在系统弹窗里用 Touch ID/密码确认。

## 已知边界

- 部分 Electron/PDF 控件不暴露文本布局或位置属性，会静默跳过，不回退到模拟点击或复制。
- 悬停取词默认关闭；开启后需要辅助功能权限。
- 浏览器扩展清单版本同步为 `0.4.9`。
