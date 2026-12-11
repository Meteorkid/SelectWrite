# 划词智写 SelectWrite 1.0.1

2026 年 12 月 11 日 · 构建号 18 · Apple Silicon · macOS 14 及以上

## 权限状态刷新

在系统设置中打开权限后，如果返回得太快，旧版可能仍然显示「未授权」。现在回到应用或点击「重新检查」时，SelectWrite 会立即读取辅助功能和屏幕录制状态，并在稍后自动复查。置顶小窗打开时会持续检查约一分钟。

检测到辅助功能授权或撤销时，划词、悬停取词和 Tab 补全会按各自的设置启动或停止监听。自动检查不会弹出授权请求。

## 开关已打开，仍显示未授权

1. 在「设置 → 数据与权限」中点「在访达中显示」，找到正在运行的 `SelectionTranslator.app`。
2. 打开对应的系统权限页面，点「＋」添加刚才定位的应用，避免选中同名旧版。只在需要截图识字或截图翻译时开启屏幕录制。
3. 按 macOS 提示确认身份。如系统提示退出并重新打开，请完成重启，再回到应用点「重新检查」。

## 安装与升级

可从应用内「检查更新」，或下载 `SelectWrite-1.0.1.zip`，退出旧版后替换「应用程序」中的 `SelectionTranslator.app`。本版采用 Ad Hoc 签名，未经 Apple 公证。升级后 macOS 可能要求重新授权。

[使用与构建说明](https://github.com/Meteorkid/SelectWrite#readme) · [隐私说明](https://github.com/Meteorkid/SelectWrite/blob/v1.0.1/PRIVACY.md) · [反馈问题](https://github.com/Meteorkid/SelectWrite/issues)
