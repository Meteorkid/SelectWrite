# 隐私说明

生效日期：2026-12-17

划词智写（原 SelectionTranslator）是一个本地优先的 macOS 菜单栏工具。它没有自有云端账户系统，也不会把历史记录、生词本或设置上传到本项目自己的服务器。

## 本机保存的数据

以下数据默认只保存在这台 Mac 上：

- `~/Library/Application Support/SelectionTranslator/history.sqlite3`：翻译历史、生词本、账户标识；敏感文本字段用 AES-GCM 加密，文件权限 `0600`。
- `~/Library/Application Support/SelectionTranslator/profiles.json`：本地账户名称与头像标识；文件权限 `0600`。整个 `SelectionTranslator` 数据目录权限为 `0700`。
- `~/Library/Application Support/SelectionTranslator/document-context-<account-uuid>.enc`：你主动粘贴或从 PDF 导入的整篇文章上下文；AES-GCM 加密保存，文件权限 `0600`。
- `~/Library/Preferences/SelectionTranslator.settings`：外观、快捷键、模型地址、上下文长度等设置。
- Keychain（service `com.meteor.SelectionTranslator`）：`apiKey` 保存你填写的模型 API Key；`documentContextKey` 保存上下文加密密钥；`historyEncryptionKey` 保存历史字段加密密钥（均为 256 位，只在本机）；`softwareLicenseDeviceToken` 保存官方构建激活后授权服务返回的本机设备令牌。激活码本身不保存在本机。
- 官方构建的试用与激活状态（试用开始日期、授权租约、随机生成的设备标识）保存在本机偏好设置中。设备标识是随机 UUID，不是硬件序列号。

卸载 App 不会自动删除上述数据。你可以手动删除 `Application Support/SelectionTranslator` 目录，并在「钥匙串访问」里删除 service `com.meteor.SelectionTranslator` 下的 `apiKey`、`documentContextKey`、`historyEncryptionKey` 与 `softwareLicenseDeviceToken`。

## 可选阅读、写作与编程功能

划词操作栏、项目摘要发送和 Tab 补全默认关闭。自定义动作和目标应用标识以明文存放在本机偏好设置，请勿把密码或密钥写进指令。写作结果不进入翻译历史。

- 「Codex 任务」在本机按关键词生成可编辑草稿，若选定了项目，会匹配最多 4 个候选路径并放入本机预览。只有主动点击「AI 细化」才把原始需求、指令和已同意附带的项目摘要发给当前模型。不会额外发送候选路径列表、手改后的任务稿或源码，也不会自动提交给 Codex。
- 其他阅读、写作、编程及自定义模型动作在点击时将指令和选区（最多 8,000 字）发给当前模型。阅读、润色和改写不使用项目摘要。只有点击「复制」才写剪贴板。点击「替换选区」会先核对前台应用、焦点、原文和范围。
- 选择项目后在本机读取部分清单和 Swift 文件头，提取技术栈、目录、脚本名和代表文件的相对路径。摘要最多 1,200 字，可先预览。启用发送后，本次会话的编程、自定义动作和 Tab 补全才会向模型附带摘要。普通翻译不附带该摘要。文件名也可能包含敏感信息，请在开启前检查。
- 启用 Tab 后，事件监听器通过按键类型判断停顿、确认和取消，不记录按键字符。只对指定应用生效，停输时可能自动发送光标前最多 400 个字符到 localhost 或 127.0.0.1。请确保本机模型服务可信，并了解它是否会转发请求。
- 为避免错写，应用会在内存里临时比对可写输入框中的完整文本（最多 32,768 个 UTF-16 单元）。不会将整个输入框作为校验数据发送给模型。

## 什么时候会联网

只有在以下情况才会发起网络请求：

1. **你主动触发翻译**：选中的文字、必要的上下文、目标语言和模型参数会发送到你配置的模型服务（例如 DeepSeek、OpenAI 兼容服务、Ollama/LM Studio 的本机地址）。请求由该服务商按其隐私政策处理。
2. **你使用 Apple 系统翻译/系统词典**：请求由 macOS 的 Translation / Dictionary 框架处理，是否联网取决于系统语言包与 Apple 的实现。
3. **你使用 AnkiConnect**：只连接你填写的本机或局域网 Anki 地址，用于发送生词卡片。
4. **Sparkle 检查更新**：App 会向 `https://github.com/Meteorkid/SelectWrite/releases/latest/download/appcast.xml` 请求版本信息；下载更新前会用 EdDSA 公钥验证签名。该请求不包含翻译内容、历史或 API Key。
5. **阅读、写作与编程功能**按上节说明访问模型服务。
6. **官方构建试用与激活**：当你在「设置 → 数据与权限 → 官方构建与激活」同步试用、输入激活码激活、刷新状态或解绑设备时，App 会向授权服务（默认 `https://www.imagentx.top`，可由构建配置覆盖）发送产品标识、随机生成的设备标识、设备名称，以及激活时你输入的激活码；刷新与解绑时发送本机设备令牌。已激活时每天最多自动刷新一次。试用或激活到期不会删除本地数据。自行从源码编译的版本不受激活限制。授权请求不包含翻译内容、历史、生词本或模型 API Key。

默认不包含分析 SDK、崩溃上报、广告 SDK，也不做使用行为埋点。

## 剪贴板与屏幕内容

- **剪贴板翻译**只在你按下快捷键或点击菜单时读取剪贴板。
- **取词降级**在必要时会向目标 App 发送一次合成 `⌘C`，读取当前选区后恢复原剪贴板内容。该操作只在本次取词期间发生。
- **截图 OCR** 只处理你框选的区域；OCR 在设备端通过 Apple Vision 完成，不上传截图。
- **整篇文章上下文**只有在你主动开启、粘贴或从 PDF 导入内容后才会参与翻译；App 本身不会自动抓取整个屏幕或整个网页。上下文和历史只在本机解密，发送给模型服务的只有翻译所需的选区与相关片段。
- **浏览器扩展**只在你点击选区旁的“译”、使用右键菜单或按扩展快捷键时，读取当前选区、选区所在段落，以及最多 6,000 字符的页面文本，通过本机 `selectiontranslator://` 协议交给 App；它不会在后台持续读取页面，也不会自行上传。页面文本是否随翻译发送取决于你触发的这次翻译和你配置的模型服务。

## 权限

首次配置可跳过授权。应用会检查当前权限状态，只有点击「请求权限」才会主动申请。权限向导的拖放内容是当前运行的应用包路径，实际授权需由你在 macOS 中确认。检测和验证本机模型时分别读取本机模型列表、向本机发送固定示例短句。

- **辅助功能**：用于读取选区和焦点、核对及写入文本、显示并接受补全建议。不保存按键记录。
- **屏幕录制**：只用于截图 OCR；不持续录屏，不保存截图。
- **安全输入**：检测到密码框或安全输入时，取词会直接跳过，不读取内容。

## 第三方组件

- **Sparkle**（MIT）：检查与安装更新，使用 EdDSA 签名验证。
- **ECDICT**（MIT）：内置英汉词典摘录，见 `Support/Resources/NOTICE.md`。
- **Apple frameworks**：Vision、Translation、Dictionary、Speech 等，按 macOS 系统能力运行。

## 联系

隐私问题请通过 GitHub Issues 联系：

https://github.com/Meteorkid/SelectWrite/issues

本项目采用 Apache License 2.0；该许可证不改变本说明中的数据处理承诺。
