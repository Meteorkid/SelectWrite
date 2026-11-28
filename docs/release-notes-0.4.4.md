# SelectionTranslator 0.4.4

`0.4.4 / build 9` 是一次输入兼容性修复，不改变界面、设置或默认快捷键。

## 剪贴板降级按当前键盘布局取词

剪贴板降级路径原先固定发送 ANSI `C` 键码。这个假设只在 QWERTY 布局成立；在 Dvorak 等布局下，物理键 `C` 产生的是别的字符，合成 `⌘C` 无法复制选区，用户会看到“没有选中文本”的结果。

本版改为在复制前解析当前键盘布局：

- 用 `TISCopyCurrentKeyboardLayoutInputSource` 取得当前布局的 Unicode 键位表；
- 用 `UCKeyTranslate` 找出真正产生字符 `c` 的虚拟键码，再发送 `⌘C`；
- 布局没有暴露键位表、或找不到 `c` 时，仍回退到 ANSI `C`（`kVK_ANSI_C`），不影响 QWERTY。

## 验证

- `xcodebuild test`：**66 tests, 0 failures**。新增 4 个键盘布局测试，覆盖大小写映射、未知字符、当前布局解析和 ANSI 回退常量。
- 当前测试机只安装了 ABC 布局，因此 Dvorak 的真实切换未在本机复现；当前布局的解析路径已在 ABC 上验证，纯映射逻辑由单元测试锁定。
- `xcodebuild analyze`：通过。
- 其余取词路径、剪贴板快照恢复、安全输入拦截和截图浮层拦截逻辑未改。

## 升级说明

- `0.4.3` 及之后版本可正常自动更新到 `0.4.4`。
- `0.4.2`、`0.4.1` 及更早版本的退出保护仍会拦住 Sparkle 自动安装；生产 appcast 对构建号 `< 8` 的旧版本只展示 “Learn More”，请从 Release 页面手动下载覆盖。
- 如果旧版本已经停在 “Ready to Install”，在活动监视器里强制退出旧 App 后，Sparkle 会继续完成替换。

## 下载

- `SelectionTranslator-0.4.4.zip`：arm64、Apache-2.0、Apple Development 开发签名，尚未 Developer ID 公证；首次打开可能需要右键“打开”。
- `SelectionTranslator-0.4.4-source.zip`：源码、测试、脚本、浏览器扩展和文档。
