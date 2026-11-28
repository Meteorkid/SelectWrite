# Sparkle 更新链路验证（本地测试包 + 生产 0.4.2 迁移）

日期：2026-11-28
环境：macOS，本地 `http://127.0.0.1:8765/appcast.xml`；生产 `https://github.com/Meteorkid/SelectionTranslator/releases/latest/download/appcast.xml`
目的：验证 Sparkle 的下载、替换、重启机制；并单独验证正式 0.4.2 的迁移边界。

> 注意：本地测试里的“0.4.2 / 7”旧包是当前 Debug 构建改版本号，包含 0.4.3 的 3 秒退出保护，不是正式 0.4.2 二进制。它只能证明更新机制本身可用，不能证明正式 0.4.2 可以自动安装。

## 步骤

1. 从 Debug 构建复制两份 App：
   - 旧包保留 `0.4.2 / 7`，把 `SUFeedURL` 改为本地 feed，`SUScheduledCheckInterval=10`。
   - 新包改为 `0.4.3 / 8`，重新 ad-hoc 签名并打成 zip。
2. 用 Sparkle `generate_appcast` + 生产私钥生成带 EdDSA 签名的本地 appcast。
3. 启动旧包，等待自动检查；Sparkle 发起 `GET /appcast.xml`，显示“A new version of 划词翻译 is available”。
4. 依次点击“Install Update”与“Install and Relaunch”。
5. 验证安装结果。

## 结果

- HTTP 日志记录 `GET /appcast.xml` 与 `GET /SelectionTranslator-0.4.3.zip`，均返回 200。
- Sparkle 完成下载，并显示“Ready to Install”。
- 点击“Install and Relaunch”后，原路径 App 被替换，`CFBundleShortVersionString` 从 `0.4.2` 变为 `0.4.3`，`CFBundleVersion` 从 `7` 变为 `8`。
- 更新后的 App 被重新拉起，进程持续运行；安装窗口关闭。
- 旧包上的启动退出保护（启动 3 秒内忽略终止、之后允许退出）没有阻塞 Sparkle 的安装终止请求。

## 边界

- 本地测试使用本地 feed + ad-hoc 测试包，不覆盖正式 Release 的 Apple Development 签名和 Gatekeeper 路径。
- 本地旧包不是正式 0.4.2 二进制；正式 0.4.2 的迁移验证见下节。
- 未验证 Developer ID 公证包在 Gatekeeper 下的首次启动或跨 Team 签名替换；正式发版前仍需用真实的 Apple Development / Developer ID 包重跑一次。

## 生产 0.4.2 → 0.4.3 验证

1. 用 `ditto -x -k dist/SelectionTranslator-0.4.2.zip /tmp/prod-update-old` 解压，`codesign --verify --deep --strict` 通过。`unzip` 解压会破坏 `Sparkle.framework` 的符号链接，随后 `codesign` 报 `a sealed resource is missing or invalid`；这是解压工具问题，不是发布包损坏。
2. （appcast 改为信息型更新之前）启动正式 0.4.2，自动检查请求 GitHub 最新 `appcast.xml`（HTTP 200），显示 0.4.3 更新说明并下载 `SelectionTranslator-0.4.3.zip`（约 4.1MB）。
3. 点击“Install and Relaunch”后，窗口停在 “Ready to Install”。`osascript -e 'tell application id "com.meteor.SelectionTranslator" to quit'` 返回 `-128`，进程不退出。
4. 根因：正式 0.4.2 的 `AppDelegate.allowQuit = false`，`applicationShouldTerminate` 始终返回 `.terminateCancel`；0.4.3 才改为启动 3 秒后允许退出。启动 5 秒后对 0.4.3 执行同一 AppleEvent，进程正常退出，修复有效。
5. 在安装等待状态强制退出旧 App 后，Sparkle 继续完成替换：`CFBundleShortVersionString` 从 `0.4.2` 变为 `0.4.3`，`CFBundleVersion` 从 `7` 变为 `8`，`codesign --verify --deep --strict` 通过。强制退出路径没有自动重启 App，手动打开后进程持续运行。
6. 处置：生产 appcast 的 0.4.3 条目加入 `<sparkle:informationalUpdate><sparkle:belowVersion>8</sparkle:belowVersion></sparkle:informationalUpdate>` 和指向 Release 页的 `<link>`。构建号 `< 8` 的旧版本只看到“Learn More”，不再触发会卡住的自动安装；0.4.3/8 不受影响，后续版本可继续正常自动更新。

## 旧版本信息型更新验证

- `0.4.1 / 6`：用 `ditto` 解压正式包，`codesign --verify --deep --strict` 通过；启动后检查生产 feed，出现 570×402 的信息型更新窗口，不是 546×402 的下载/安装窗口，符合 `< 8` 的 “Learn More” 路径。
- `0.4.3 / 8`：用 `ditto` 解压正式包，启动并触发检查；`SULastCheckTime` 已更新，说明 feed 请求成功；因为没有更高版本，未出现更新窗口，信息型标签没有反向影响当前版本。

## 0.4.4 键盘布局回归

- `KeyboardLayoutTests` 覆盖纯映射的大小写归一、未知字符返回 nil、当前布局能解析 `c`、ANSI C 常量仍为 8；全量 66 tests 通过。
- 当前测试机只安装 ABC（`com.apple.keylayout.ABC`）布局；Dvorak 未安装，未做真实布局切换验证。`UCKeyTranslate` 的 Dvorak 分支按当前布局数据解析，理论上不再固定 ANSI C，但发布前如需更强证据，应在安装了 Dvorak 的机器上跑一次真实选区复制。
- 0.4.4 的 appcast 条目也带 `<sparkle:informationalUpdate><sparkle:belowVersion>8</sparkle:belowVersion>`；否则 0.4.2/7 会再次看到 0.4.4 的安装入口并卡住。0.4.3/8 的构建号不小于 8，仍走正常自动更新。

## 0.4.3 → 0.4.4 生产 feed 回归

- 用正式 `0.4.3 / 8` 包启动并把 `SULastCheckTime` 调到前一晚，自动检查生产 feed；出现 570×402 的 “Software Update” 窗口，标题为 `SelectionTranslator 0.4.4`，按钮为 `Skip This Version`、`Remind Me Later`、`Install Update`。说明 0.4.4 条目的 `belowVersion 8` 没有把构建号 8 误判为信息型更新。
- 点击 `Install Update` 后经过下载与 “Updating 划词翻译” 阶段，进程被替换并重新拉起；`CFBundleShortVersionString` 从 `0.4.3` 变为 `0.4.4`，`CFBundleVersion` 从 `8` 变为 `9`，`codesign --verify --deep --strict` 通过。0.4.3 的退出保护没有阻塞安装。
- 重新用 `ditto` 解压正式 `0.4.2 / 7`，在同样清空 `SULastCheckTime` 的条件下检查新 feed：窗口文案为 “Would you like to learn more about this update on the web?”，按钮为 `Learn More…`，没有 `Install Update`。说明 0.4.4 条目的信息型限制对 0.4.2 仍生效，不会再次触发卡住的自动安装。
- 测试副本位于 `/tmp/prod-043`（已被更新为 0.4.4/9）与 `/tmp/prod2-042-new`；测试前备份、测试后已恢复 `com.meteor.SelectionTranslator` 偏好（`SULastCheckTime` 回到 `2026-11-28 08:07:05 +0000`）。

## 0.4.5 AppIcon 回归

- `assetutil --info` 确认 `Assets.car` 有 10 个 `Icon Image` rendition，覆盖 16、32、64、128、256、512、1024 像素；构建产物包含 `Contents/Resources/AppIcon.icns`，`Info.plist` 的 `CFBundleIconName` 为 `AppIcon`。
- 用临时 bundle ID 复制已签名 App 并重新注册 LaunchServices 后，`NSWorkspace.icon(forFile:)` 能读回蓝色圆角“译”图标，说明资产目录和 `CFBundleIconName` 生效。
- 原 bundle ID 的 `NSWorkspace` 读数一度仍是通用文稿图标，属于 LaunchServices/Finder 图标缓存；重新登录、重启 Finder 或安装后系统会刷新。用新 bundle ID 验证排除了图标资产本身的问题。
- 图标预览保存为 `docs/screenshots/app-icon.png`；`scripts/generate-app-icon.swift` 可复现生成主 App 与 Safari 容器 App 的完整尺寸。

## 0.4.4 → 0.4.5 生产 feed 回归

- 正式 `0.4.4 / 9` 测试副本自动检查生产 feed，出现 570×402 的 “Software Update” 窗口和 `Install Update` 按钮；说明 0.4.5 的 `belowVersion 8` 对构建号 9 不生效，仍走正常更新。
- 首次启动副本时 LaunchServices 校验延迟，`Install Update` 点击落在 App 启动后的约 0.2 秒内；日志显示 `applicationShouldTerminate` 返回 `NSTerminateCancel`，窗口停在 `Updating 划词翻译`。这是 3 秒启动宽限期的边界，不是 0.4.4 更新链路失败。
- 等超过 3 秒后发送 Quit AppleEvent，日志返回 `NSTerminateNow`；Sparkle 完成替换，`CFBundleShortVersionString` 变为 `0.4.5`、`CFBundleVersion` 变为 `10`，`codesign --verify --deep --strict` 通过。手动退出路径没有自动重启。
- 真实用户场景里，更新窗口要等下载完成后才会出现，通常已超过启动宽限期；但如果用户在首次启动后 3 秒内点击安装，仍可能遇到同一等待。后续可把“启动宽限”改为“已收到 `applicationDidFinishLaunching` 且场景初始化完成”的更明确状态，而不是纯计时。
- 测试前备份、测试后已恢复 `com.meteor.SelectionTranslator` 偏好（`SULastCheckTime` 回到 `2026-11-28 08:07:05 +0000`）。

## 0.4.6 启动退出边界修复

- `ApplicationTerminationPolicy` 移除 `processStartedAt` 与 3 秒计时，改为 `hasFinishedLaunching`：`AppDelegate` 只在 `applicationDidFinishLaunching` 完整结束后置真；此前 AppKit 的 SwiftUI 场景初始化退出请求仍返回 `NSTerminateCancel`。
- `ApplicationTerminationTests` 更新为 4 个用例：启动完成前取消、完成后允许、完成后立即允许、测试宿主始终取消；全量 67 tests、0 failures，`xcodebuild analyze` 通过。
- 对构建出的 0.4.6 App 执行 AppleEvent quit：启动后约 1 秒发送，日志返回 `NSTerminateNow` 并退出，说明完成后不需要再等固定计时；启动早期场景请求的 `NSTerminateCancel` 仍出现在日志中，早期保护没有丢失。
- 0.4.5 及更早版本升级到 0.4.6 时仍执行旧应用的 3 秒计时器；本修复从 0.4.6 起对后续 Sparkle 安装生效。

## 0.4.6 生产 feed 回归

- 正式 `0.4.5 / 10` 副本检查 0.4.6 生产 feed，出现 570×402 的 “Software Update” 窗口与 `Install Update`；点击后因为副本实际启动到点击不足 3 秒，旧版 `0.4.5` 的计时器仍返回 `NSTerminateCancel`，窗口停在 “Updating”。等待超过 3 秒后发送 Quit AppleEvent，旧进程返回 `NSTerminateNow`，Sparkle 完成替换；版本变为 `0.4.6 / 11`，`codesign --verify --deep --strict` 通过。手动退出路径没有自动重启。
- 重新用 `ditto` 解压正式 `0.4.3 / 8` 到 `/tmp/prod-046-043`，检查 0.4.6 feed；窗口是正常 “Software Update”，按钮包含 `Install Update`，说明 `belowVersion 8` 没有把构建号 8 误判为信息型。点击后同样因自动测试点击落在启动后不足 3 秒而被旧计时器取消；等待超过 3 秒后 Quit，Sparkle 完成替换为 `0.4.6 / 11`，签名通过。证实 0.4.3 仍可自动更新，0.4.6 的修复从下一轮更新开始生效。
- 正式 `0.4.2 / 7` 副本检查 0.4.6 feed，出现 570×402 窗口，文案为 “Would you like to learn more about this update on the web?”，按钮为 `Remind Me Later`、`Learn More…`、`Skip This Version`，没有 `Install Update`；`belowVersion 8` 对 0.4.2 继续生效。
- 对 0.4.6 App 单独执行启动后约 1 秒的 AppleEvent quit，日志为 `NSTerminateNow` 并退出；启动早期 SwiftUI 场景请求的 `NSTerminateCancel` 仍在日志中。测试后恢复 `com.meteor.SelectionTranslator` 偏好，`SULastCheckTime` 回到 `2026-11-28 08:07:05 +0000`，无 SelectionTranslator 进程运行。

## 0.4.7 OCR 多栏与表格回归

- `OCRTextLayout` 现在先尝试规则表格，再尝试 2 栏及更多栏，最后回退单栏。表格按行输出、单元格之间用 `\t`；文章分栏按全宽标题/页脚切段后，段内从左到右读栏。
- 新增 4 个 XCTest：三栏文章、4×3 表格、标题 + 表格混合、2 列表格；`OCRTextLayoutTests` 18 个用例全过，全量 71 tests、0 failures，`xcodebuild analyze` 通过。
- 真实 Vision 合成页面验证：1600×1000 三栏页面输出 `A1 column text`、`A2…`、`A3…`，随后 `B1…`、`B2…`、`B3…`，最后 `C1…`、`C2…`、`C3…`，栏顺序正确；标题与栏间空行受 Vision 行框和原始绘制间距影响，但未出现跨栏串行。
- 同一个合成表格页面输出 `Name\tAge\tCity` / `Alice\t30\tBeijing` / `Bob\t25\tShanghai` / `Carol\t41\tShenzhen`，列没有错位，也没有把表头并成一行。
- 已知边界：合并单元格、跨行跨列、竖排、倾斜拍照、手写表格未覆盖；表格列宽完全相等时可能与等宽文章行无法区分，回退普通阅读顺序。

## 0.4.7 启动自动终止回归与 0.4.8 修复

- 0.4.7 构建出的 App 通过 `open -n` 启动后约 0.2 秒被 AppKit automatic termination 关闭：日志为 `applicationShouldTerminate: NSTerminateNow`，随后 `Termination complete`。
- 根因不是显式退出：`NSApp.windows` 只有一个 `NSStatusBarWindow:true:(0.0, -17.0, 34.0, 33.0)`；0.4.6/0.4.7 的 `hasFinishedLaunching` 在 `applicationDidFinishLaunching` 后为真，`applicationShouldTerminate` 直接放行，未区分 automatic termination。
- 0.4.8 改为仅在 `explicitTerminationRequested` 为真、当前有 AppleEvent，或存在尺寸至少 200×100 的可见应用窗口时放行；34×33 的 `NSStatusBarWindow` 被排除。菜单“退出”调用 `requestTermination()` 设置显式标记；AppleEvent quit/系统注销由 `NSAppleEventManager.currentAppleEvent` 识别。
- 0.4.8 Debug App 启动后持续运行超过 10 秒；日志显示 automatic termination 返回 `NSTerminateCancel`、`Termination aborted`。随后发送 AppleEvent quit，返回 `NSTerminateNow` 并正常退出。
- `ApplicationTerminationTests` 从 4 个用例扩展到 5 个：启动前取消、启动后无显式请求且无可见窗口取消、可见更新窗口允许、显式退出允许、测试宿主取消。全量 72 tests、0 failures，`xcodebuild analyze` 通过。
