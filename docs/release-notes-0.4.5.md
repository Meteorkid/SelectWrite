# SelectionTranslator 0.4.5

`0.4.5 / build 10` 是品牌图标版本，功能、快捷键、数据格式和默认设置均未改变。

## 自定义 AppIcon

- 主 App 新增 `Support/Assets.xcassets/AppIcon.appiconset`，包含 16、32、64、128、256、512、1024 像素的完整 10 个槽位。
- 图标沿用设置页 `STBrandMark` 的蓝色渐变和白色“译”字形：圆角方形主体、左上玻璃高光、细白描边和轻微投影；小尺寸减少玻璃层，保证对比度。
- `CFBundleIconName` 指向 `AppIcon`，构建时由 asset catalog 生成 `AppIcon.icns` 与 `Assets.car`。
- Safari 容器 App 的 `AppIcon.appiconset` 同步生成同一套图标。
- 图标由 `scripts/generate-app-icon.swift` 以 AppKit 绘制，不依赖外部图片素材，便于后续调整品牌色或字形后重新生成。

## 验证

- `xcodebuild test`：**66 tests, 0 failures**，与 0.4.4 基线一致；本次没有新增业务逻辑。
- `xcodebuild analyze`：通过。
- 构建产物包含 `Contents/Resources/AppIcon.icns` 和 `Assets.car`；用新 bundle ID 的临时副本通过 `NSWorkspace.icon(forFile:)` 能读回新图标。原 bundle ID 的 Finder 图标可能受 LaunchServices 缓存影响，重新登录或重启 Finder 后会刷新。
- 图标预览见 `docs/screenshots/app-icon.png`。

## 升级说明

- `0.4.4` 及之后版本可正常自动更新到 `0.4.5`。
- `0.4.2`、`0.4.1` 及更早版本仍会因旧版退出保护无法完成 Sparkle 自动安装；生产 appcast 对构建号 `< 8` 的旧版本只展示 “Learn More”，请从 Release 页面手动下载覆盖。

## 下载

- `SelectionTranslator-0.4.5.zip`：arm64、Apache-2.0、Apple Development 开发签名，尚未 Developer ID 公证；首次打开可能需要右键“打开”。
- `SelectionTranslator-0.4.5-source.zip`：源码、测试、脚本、图标资产生成器和文档。
