# SelectionTranslator 0.4.6

`0.4.6 / build 11` 修复 App 启动阶段与 Sparkle 安装退出之间的边界，不改变界面、快捷键或数据格式。

## 启动完成状态取代 3 秒计时

0.4.3 引入的退出保护原本用“进程启动满 3 秒”判断是否可以退出。这个计时器解决了 SwiftUI `MenuBarExtra` 场景初始化期间的提前退出，但也带来一个边界：如果 Sparkle 安装请求恰好落在启动后的 3 秒内，`applicationShouldTerminate` 会返回取消，安装窗口停在 “Updating”。

本版把判断改为明确的启动状态：

- `AppDelegate` 在 `applicationDidFinishLaunching` 完整结束后设置 `hasFinishedLaunching = true`；
- 在这里之前收到的 AppKit 场景初始化退出请求继续取消；
- 启动完成后，菜单、系统注销和 Sparkle 安装的退出请求立即允许，不再等待固定计时；
- XCTest 宿主仍然始终取消退出。

## 验证

- `xcodebuild test`：**67 tests, 0 failures**。`ApplicationTerminationTests` 覆盖启动完成前取消、完成后允许、完成后立即允许、测试宿主始终取消。
- `xcodebuild analyze`：通过。
- 构建出的 App 启动后执行 AppleEvent quit，日志返回 `NSTerminateNow`；启动早期由 SwiftUI 场景触发的退出请求仍返回 `NSTerminateCancel`。
- 0.4.5 及更早版本在升级到 0.4.6 时仍使用旧计时器；真正的启动状态修复从 0.4.6 开始对后续更新生效。

## 升级说明

- `0.4.5` 及之后版本可正常自动更新到 `0.4.6`；0.4.6 起后续 Sparkle 安装不再受 3 秒启动计时影响。
- `0.4.2`、`0.4.1` 及更早版本仍会因旧版退出保护无法完成 Sparkle 自动安装；生产 appcast 对构建号 `< 8` 的旧版本只展示 “Learn More”，请从 Release 页面手动下载覆盖。

## 下载

- `SelectionTranslator-0.4.6.zip`：arm64、Apache-2.0、Apple Development 开发签名，尚未 Developer ID 公证；首次打开可能需要右键“打开”。
- `SelectionTranslator-0.4.6-source.zip`：源码、测试、脚本、图标资产生成器和文档。
