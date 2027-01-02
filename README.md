<p align="center">
  <img src="Support/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="104" alt="SelectWrite 应用图标">
</p>

# 划词智写 SelectWrite

在 Mac 上选中文字，翻译、精读或改写。写代码时，输入一句需求，选择项目目录，就能在本机整理出一份可以交给 Codex 的任务稿。

**v1.0.7 · build 24**　macOS 14+ · Apple Silicon · Apache-2.0

[下载 Mac 版](https://www.imagentx.top/downloads/selectwrite/SelectWrite-1.0.7.zip) · [GitHub 备份](https://github.com/Meteorkid/SelectWrite/releases/download/v1.0.7/SelectWrite-1.0.7.zip) · [所有版本](https://github.com/Meteorkid/SelectWrite/releases) · [更新说明](docs/release-notes-1.0.7.md) · [隐私说明](PRIVACY.md)

> 产品页与二创社区：[Meteor Store](https://www.imagentx.top/zh/products/selection-translator) · [讨论与二创社区](https://www.imagentx.top/zh/products/selection-translator/community)

> Also from Meteor Store: [XIsland](https://www.imagentx.top/zh/products/xisland?utm_source=github&utm_medium=readme&utm_campaign=selectwrite) — macOS 刘海灵动岛，集中查看和审批 Claude Code / Codex / Cursor 会话（7 天试用）。

## 先试一句需求

> 给登录按钮加上加载状态，防止重复提交。

1. 从菜单栏打开「生成 Codex 任务…」。首次启动也可以在配置向导的第 3 步点「打开示例任务」。
2. 在左侧写下需求。想让任务稿带上项目线索时，点「项目 → 选择…」，选中项目根目录。
3. 按 **⌘↩** 在本机生成任务稿。对于上面的需求，可以检查验收条件是否涵盖慢网络下连续点击、按回车、失败后重试以及超时后结束加载。
4. 直接在右侧编辑，点「复制任务」，再粘贴到 Codex。应用不会自动发送任务、运行项目命令或修改代码。

本机生成使用关键词和规则，无需模型、API Key 或系统授权。候选文件和建议的验收条件需要人工核对。需要更多细节时，可配置模型后点「AI 细化」。这一步使用左侧原始需求，不会将右侧手改稿当作输入。

## 安装与升级

下载并解压 `SelectWrite-1.0.7.zip`，退出旧版，把应用放入「应用程序」后打开。请先确定安装位置再授权。本版本使用 Apple Development 证书签名，未经 Apple 公证。若 macOS 阻止启动，可以核对发布来源后从源码构建。

SelectWrite 原名 SelectionTranslator。为兼容旧版，应用包仍叫 `SelectionTranslator.app`，沿用原应用标识 `com.meteor.SelectionTranslator`、数据目录、钥匙串服务和 `selectiontranslator://` 协议。旧用户可从菜单栏选择「配置向导…」查看新功能。如果系统要求，请为新版本重新确认权限。

### 第 1 步　按需授权

| 要使用的功能 | 所需权限 |
| --- | --- |
| 本机生成任务、输入翻译、剪贴板翻译 | 无需以下两项权限 |
| 划词、悬停取词、原位替换、Tab 补全 | 辅助功能 |
| 截图翻译、静默 OCR | 屏幕录制 |

在向导或「设置 → 数据与权限」点对应的设置按钮。

- **macOS 27.3 及以上：** 打开的是「隐私与安全性 → 系统与 App 保护覆盖」等新列表。点列表左下角「＋」，选择本应用并按系统提示确认（有开关时再打开）。浮窗会自动停靠在该列表左侧或右侧。
- **macOS 27.3 以下：** **按住置顶小窗虚线框中的应用，拖入系统权限列表**，打开同名开关并按系统提示确认身份。列表中已有该应用时，可直接开启。

如果已经确认过，应用仍显示「未授权」，点「在访达中显示」定位当前运行的应用，再用系统列表里的「＋」添加或重新选择这一份，避免选中同名旧版。回到向导后会自动检查，也可以点「重新检查」。如系统要求重启，请退出并重新打开这一份应用。

### 第 2 步　选择模型

- **本机 Ollama**　启动 Ollama，点「检测本机模型」，选一个已下载的对话模型，再点「验证并使用」。验证仅发送固定示例短句，收到有效回复后才切换翻译和写作配置。
- **其他服务**　在「设置 → 翻译」选择服务，核对兼容 OpenAI 的 API 地址与模型名，按需填写 API Key 并点「测试连接」。支持 DeepSeek、OpenAI、LM Studio 等。在线服务会收到请求中的文本。
- **暂时跳过**　仍可生成本机任务稿，使用系统词典和内置英汉词库。整句翻译可尝试 macOS 系统翻译，可用语言取决于系统版本和语言包。

### 第 3 步　划词、替换和补全

在「设置 → AI 助手」开启「划词后显示操作栏」。拖选一段文字，选择需要的动作。开启操作栏会暂停划词后立即翻译，关闭后可恢复原来的划词方式。

同一页面的「常用功能」可以隐藏阅读动作、写作动作或「编程与 Codex 任务」。关闭「编程与 Codex 任务」后，菜单栏的「生成 Codex 任务…」、划词操作栏的「Codex 任务」和编程动作、项目上下文与 Tab 补全都会隐藏并停用；已保存的配置会保留，重新打开即可恢复。

| 入口 | 可以做什么 |
| --- | --- |
| 翻译 | 沿用原有翻译流程，结合选区上下文、术语表或已启用的文章上下文 |
| Codex 任务 | 将选区作为需求，在本机生成可编辑的任务稿 |
| 阅读 | 解释术语、精读选中的论文段落。请对照原文核对数字、单位和结论 |
| 写作 | 润色或改写。先预览，再选择「复制」或「替换选区」 |
| 编程 | 优化提示词、补全需求、生成验收条件 |
| 自定义 | 添加最多 4 个动作。指令以明文保存在本机，请勿填写密钥 |

原位替换会核对前台应用、焦点、选区范围和原文。部分 Electron、浏览器和 PDF 控件不公开可写选区，这时请复制结果。

**Tab 补全默认关闭。** 在「设置 → AI 助手」选择一个目标应用，配置可信的本机模型服务，再开启补全。在兼容的输入框中键入至少 4 个字符，稍作停顿，出现候选后按浮窗提示用 Tab 或 ⌥Tab 接受，用 Esc 取消。输入法会影响接受键。能否在 Codex 等第三方应用中显示候选，取决于当前输入框是否向 macOS 提供光标位置和可写文本。

### 试用与激活（官方构建）

SelectWrite 采用 Apache-2.0 开源，随 Mac 桌面效率包免费附赠，不单独收费。官方构建带 7 天试用：首次启动后开始计算，试用状态可在「设置 → 数据与权限 → 官方构建与激活」查看和同步。购买效率包或 Meteor Pass 后得到激活码，在同一页输入即可激活，最多绑定 3 台设备；换机前在旧设备点「解绑这台设备」释放名额。激活后应用每天最多自动刷新一次授权状态，暂时连不上授权服务时有 3 天离线宽限。

激活用于确认官方构建与支持权益，不锁源码：自行从源码编译的版本不受激活限制，Apache-2.0 授予的权利不变。试用或激活到期不会删除翻译历史、生词本和设置，激活入口一直保留。授权请求只发送产品标识、随机生成的设备标识、设备名称和你输入的激活码，细节见[隐私说明](PRIVACY.md)。

## 翻译与阅读

- **悬停取词**　在「设置 → 翻译」开启「按住 Control 悬停取词」。按住 Control，把鼠标停在单词上约 0.45 秒，点击词旁的「译」或按设置继续悬停即可查询。取词不改变选区和剪贴板。
- **划词翻译**　可选浮标、选中后立即翻译或连按两次 Control 翻译。浮窗优先贴近选区，Esc 或点击外部关闭。
- **离线词典与翻译**　可使用系统词典、内置 ECDICT 英汉词库和缓存。模型或系统翻译不可用时，面板保留原文以便复制。
- **文章上下文**　在「设置 → 上下文」粘贴正文或导入 PDF，按本地账户加密保存。开启后，翻译请求可附带与选区相关的片段。
- **截图 OCR**　在设备上识别框选区域，支持多栏、段落和规则表格。静默 OCR 直接复制文字。截图翻译可能将识别出的文字交给模型。
- **历史与生词本**　按本地账户区分收藏，支持搜索、朗读、JSONL 和 CSV 导出。安装 Anki 和 AnkiConnect（代码 `2055492159`）后，可在「设置 → 上下文」测试连接并发送收藏。
- **外观与启动**　支持原生与液态玻璃外观，可从 Dock 或菜单栏打开设置，在「数据与权限」中配置登录时启动和排除的应用。参见[界面设计](docs/ui-redesign.md)与[液态玻璃说明](docs/liquid-glass.md)。

## 默认快捷键

| 动作 | 快捷键 |
| --- | --- |
| 划词翻译 | ⌥D |
| 剪贴板翻译 | ⌥V |
| 输入翻译 | ⌥A |
| 截图 OCR | ⌥O |
| 静默 OCR | ⌥⇧S |
| 历史与生词本 | ⌥L |
| 打开设置 | ⌥, |
| 在任务窗口本机生成 | ⌘↩ |

全局快捷键可在「设置 → 快捷键」中调整，至少保留一个修饰键。

## 数据与隐私

- 选择项目后，应用在本机读取部分清单和 Swift 文件头，提取技术栈、目录、脚本名和相对路径，最多匹配 4 个候选文件。应用不会自动判断当前窗口属于哪个项目。
- 发送项目摘要默认关闭。开启后，编程、自定义动作、AI 细化和 Tab 补全可附带最多 1,200 字摘要。文件名可能含敏感信息，请先检查。普通翻译、术语解释、论文精读、润色和改写不附带项目摘要。
- 阅读、写作、编程及自定义模型动作会把指令和选区交给当前服务。Tab 补全仅连接 `localhost` 或 `127.0.0.1`，停输后可能自动发送光标前最多 400 个字符。请确认本机服务不会将内容转发给第三方。
- 翻译历史、生词本和文档上下文保存在本机，敏感字段使用 AES-GCM 加密。API Key 和加密密钥由系统钥匙串保存。写作结果不进入翻译历史。
- 更多数据范围、剪贴板降级、联网时机和删除方式见[隐私说明](PRIVACY.md)。

## 更新

在菜单栏或「设置 → 数据与权限」点「检查更新」。Sparkle 使用[更新源](https://github.com/Meteorkid/SelectWrite/releases/latest/download/appcast.xml)和原有的 EdDSA 公钥校验更新。自动检查间隔为一天，安装前仍需确认。Sparkle 签名与 Apple 公证是两项独立机制。

若旧版无法正常启动或获取更新，请从 [GitHub Releases](https://github.com/Meteorkid/SelectWrite/releases/latest) 手动下载安装。尤其是 v0.4.6 和 v0.4.7，可能在打开后自动退出。

## 构建与测试

在装有 Xcode 和 XcodeGen 的 Mac 上，从项目根目录执行以下命令。首次构建会通过 Swift Package Manager 获取 Sparkle。

```bash
brew install xcodegen
./scripts/build.sh
open build/DerivedData/Build/Products/Debug/SelectionTranslator.app
```

项目文件和 scheme 继续使用 SelectionTranslator。运行逻辑测试可用以下命令。

```bash
xcodebuild test \
  -project SelectionTranslator.xcodeproj \
  -scheme SelectionTranslator \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData
```

界面测试使用单独的 `SelectionTranslatorUITests` scheme，需要在本机为测试工具允许 UI 自动化。

```bash
xcodebuild test \
  -project SelectionTranslator.xcodeproj \
  -scheme SelectionTranslatorUITests \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData
```

## 可选浏览器扩展

### Chrome 和 Edge

1. 在浏览器扩展页开启「开发者模式」。
2. 点「加载已解压的扩展程序」，选择 `browser-extension/chrome`。
3. 在网页中选中文字，点击「译」、使用右键菜单或按 `Ctrl+Shift+Y`。首次使用时，浏览器可能询问是否允许打开 `selectiontranslator://`。

扩展可把选区、所在段落和最多 6,000 个字符的页面正文交给本机应用。只需翻译选区时，也可直接用 ⌥D，无需安装浏览器扩展。

### Safari

将 `YOUR_TEAM_ID` 替换为自己的 Apple Developer Team ID，在仓库根目录构建并签名。

```bash
xcodebuild \
  -project 'browser-extension/safari-project/SelectionTranslator Safari/SelectionTranslator Safari.xcodeproj' \
  -scheme 'SelectionTranslator Safari' \
  -destination 'platform=macOS' \
  -derivedDataPath build/SafariDerivedData \
  CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM=YOUR_TEAM_ID build
```

打开生成的 `SelectionTranslator Safari.app`，在 Safari 的「设置 → 扩展」中启用扩展，授予所需的网站访问权限并刷新网页。点击「译」时，按提示确认使用外部协议打开应用。

## 许可与版本记录

本项目采用 [Apache License 2.0](LICENSE)。源码开放，任何人都可以按许可证使用、修改和分发，自行编译不受官方构建激活机制限制；收费的是官方构建、效率包与支持权益，不是源码本身。Sparkle 与 ECDICT 采用 MIT 许可，参见[第三方声明](Support/Resources/NOTICE.md)。历次更新见 [CHANGELOG.md](CHANGELOG.md)。
