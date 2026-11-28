# SelectionTranslator 0.4.8

`0.4.8 / build 13` 修复 0.4.6 引入的启动自动终止问题，并保留 0.4.7 的 OCR 多栏/表格版面。

## 启动自动终止修复

0.4.6 把退出保护从“启动满 3 秒”改成 `hasFinishedLaunching`，解决了 Sparkle 在启动早期退出被取消的问题。但 AppKit 对无普通窗口的菜单栏 App 会发起 **automatic termination**；此时 `hasFinishedLaunching` 已为真，而 `applicationShouldTerminate` 直接放行，导致 App 在启动后约 0.2 秒自动退出。

0.4.8 在保持 Sparkle 可安装的前提下重新区分退出来源：

- `applicationShouldTerminate` 不再把所有“已完成启动”的请求都放行；
- AppKit **automatic termination** 在无显式退出请求、无可见应用窗口时返回 `NSTerminateCancel`；
- `NSStatusBarWindow`（约 34×33，菜单栏 App 始终存在）不计入“可见应用窗口”；Sparkle 的 570×402 更新窗口、设置窗口等才计入；
- 菜单里的“退出”会先设置 `explicitTerminationRequested`，再调用 `NSApp.terminate(nil)`；
- AppleEvent 退出（`osascript quit`、系统注销）通过 `NSAppleEventManager.currentAppleEvent` 识别为显式请求；
- XCTest 宿主仍始终取消退出。

## OCR 多栏与表格

0.4.7 的 `OCRTextLayout` 继续有效：

- 2 栏、3 栏及更多文章分栏按垂直空白带切分，全宽标题/页脚/分节标题作为分段边界，段内按栏从左到右读取；
- 连续至少 3 行、每行至少 2 个单元格且左边缘跨行对齐的规则表格按行输出，单元格之间用制表符 `\t`；
- 表格前的标题/正文仍按普通段落重建；2 列和 3 列以上表格均覆盖。

## 验证

- 全量 **72 tests, 0 failures**，`xcodebuild analyze` 通过；`ApplicationTerminationTests` 覆盖启动前取消、启动后自动终止取消、可见更新窗口允许、显式退出允许、测试宿主取消。
- 0.4.8 App 启动后持续运行超过 10 秒；日志中的 automatic termination 返回 `NSTerminateCancel`，不再出现启动后自动退出。
- AppleEvent `quit` 返回 `NSTerminateNow` 并正常退出。
- OCR 真实 Vision 合成页面验证：三栏顺序和 4×3 表格制表符输出正确；详细记录见 `docs/qa-sparkle-update-2026-11-28.md`。

## 升级说明

- **0.4.6 / 0.4.7 会在启动后自动退出，不能可靠地自动更新；请从 Release 页面手动下载 0.4.8 覆盖安装。**
- 0.4.5 及更早版本仍使用旧计时器，能正常看到 0.4.8 更新并安装；0.4.2/0.4.1 仍受 `belowVersion 8` 信息型更新限制，只显示 “Learn More”。
- 发布包仍为 Apple Development 签名，尚未 Developer ID 公证；首次打开可能需要右键“打开”。

## 下载

- `SelectionTranslator-0.4.8.zip`：arm64、Apache-2.0。
- `SelectionTranslator-0.4.8-source.zip`：源码、测试、脚本、图标资产生成器和文档。
