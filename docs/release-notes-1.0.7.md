# 划词智写 SelectWrite 1.0.7

2027 年 1 月 2 日 · 构建号 24 · Apple Silicon · macOS 14 及以上

## 官网自托管更新源

- **Sparkle 自动更新源切换至 `https://www.imagentx.top/downloads/selectwrite/appcast.xml`**：国内网络下无需访问 GitHub 即可自动检查与下载更新，继续保留 Sparkle EdDSA 双重签名校验（feed 签名 + ZIP 安装包签名）。
- **`scripts/appcast.sh` 同步更新**：后续发版生成的 `appcast.xml` 会直接指向官网 `www.imagentx.top/downloads/selectwrite/`，`<link>` 保留对应 GitHub Release 标签页。
- 本版沿用 1.0.3–1.0.6 相同的 `Apple Development` 签名证书（`TeamIdentifier=4K448F92VW`），覆盖安装无需重新授权。

## 安装

退出旧版后，用 `SelectWrite-1.0.7.zip` 解压替换「应用程序」中的 `SelectionTranslator.app`。本版未经 Apple 公证。

[使用与构建说明](https://github.com/Meteorkid/SelectWrite#readme) · [隐私说明](https://github.com/Meteorkid/SelectWrite/blob/main/PRIVACY.md) · [反馈问题](https://github.com/Meteorkid/SelectWrite/issues)
