# Linea

![Linea 图标](Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256.png)

Linea 是一个轻量、原生、多光标的 macOS 纯文本编辑器。窗口、菜单和标签栏使用 AppKit / SwiftUI 搭建，编辑与布局由自建的 [LineaCore](Packages/LineaCore) 和 [LineaTextUI](Packages/LineaTextUI) 承担：前者是基于 piece tree 的文本内核（文本、行索引、选区、事务、撤销、多光标），后者基于 CoreText 做视口虚拟化布局与直接绘制。

- 只支持 Apple 芯片（arm64），最低 macOS 14。
- 只处理 UTF-8 纯文本，不换行、横向滚动，跟随系统浅色/深色外观。
- 正常退出时保存会话；下次启动恢复窗口、标签、光标和滚动位置。
- 由 GitHub Actions 构建，使用 Developer ID 签名并经 Apple 公证，以 DMG 分发。

## 功能

- 多窗口、每窗口多标签；新建、打开多个文件、保存、另存为。
- 支持把 txt、md、json、xml、py、php、sh 等常见纯文本与源码文件拖入窗口打开，也可在 Finder「打开方式」中选择 Linea。
- 点击标签栏空白处与 ⌘N / ⌘T 一样新建标签。
- 未命名文档显示为 `Untitled N`；有未保存修改的标签显示圆点。
- 行号、当前文档查找与替换、独立撤销栈。
- 行号与正文在行带内垂直居中，正文与行号分隔线之间保留左侧留白。
- 字号可在 10–24pt 之间缩放（⌘+ / ⌘- / ⌘0），调整结果跨启动保留。
- 跟随系统外观，纯文本编辑器关闭拼写检查、自动更正、智能引号和自动补全。
- 粘贴始终按纯文本处理，不会带入来源应用的字体和颜色。
- 保存前检测文件是否被其他程序修改；可覆盖或重新载入。
- 关闭未保存标签时提示保存、放弃或取消。

## 快捷键

| 操作 | 快捷键 |
| --- | --- |
| 新建标签 | ⌘N / ⌘T |
| 新建窗口 | ⇧⌘N |
| 打开文件 | ⌘O |
| 关闭标签 / 窗口 | ⌘W / ⇧⌘W |
| 保存 / 另存为 | ⌘S / ⇧⌘S |
| 查找 / 替换 | ⌘F / ⌥⌘F |
| 下一个 / 上一个匹配 | ⌘G / ⇧⌘G |
| 放大 / 缩小 / 实际大小 | ⌘+ / ⌘- / ⌘0 |
| 选择当前行 | ⌘L |
| 选择下一个相同文本 | ⌘D |
| 选择全部相同文本 | ⌃⌘G |
| 在选中行尾添加光标 | ⇧⌘L |
| 添加光标 | ⌘ + 点击文本 |
| 折叠多光标 | Esc |
| 撤销 / 重做 | ⌘Z / ⇧⌘Z |

纯光标时第一次按 ⌘D 会先选中当前单词，再按一次才开始逐个追加匹配项。原生 Shift+Control+点击仍然可用。查找操作会把多光标折叠为单个光标。删除、方向键等原生编辑命令会作用于所有光标；连续输入也会保持所有光标。

⌘L 只选中光标所在逻辑行的内容，不包含行尾换行符；多光标时每个光标各自选中所在行，同一行的多个光标合并为一个选区。

⇧Return（Shift+Enter）不拆分当前行：无论光标在行首、行中还是行尾，都在当前逻辑行末尾插入换行，新行与原行为前后关系，光标停在新行行首，一次撤销即可回退。存在非空选区时保持系统默认的 Return 行为。

多光标数量与剪贴板行数完全相等时，粘贴会按行分发：剪贴板按 LF / CR / CRLF 分割，各光标按文档位置依次获得对应一行，每个光标只插入该行内容，不会因粘贴新增逻辑行；末尾换行只移除它自己产生的空项。行数不一致、只有一个光标或存在非空选区时，仍按原有整段粘贴行为处理。

## 会话恢复

会话文件位于：

```text
~/Library/Application Support/Linea/
├── Session/
│   ├── current.json          # 最近一次正常退出写入的会话清单
│   ├── consumed.json         # 启动恢复时的消费标记
│   └── failed-*.json         # 无法读取时归档的旧清单
└── Sessions/
    └── <sessionID>/
        └── <tabID>.txt       # 仅修改过的文件和未命名文档的文本草稿
```

行为说明：

- **编辑期间不写任何恢复快照。** 只有正常退出时，才在后台写草稿和清单，写完后再结束应用。
- 退出写会话期间会暂时冻结编辑和标签操作，避免快照之后的新修改丢失；如果写入失败并取消退出，会恢复编辑。
- 已保存且未修改的文件只记录路径，不复制内容。
- 已修改的本地文件和未命名文档会写 UTF-8 文本草稿；恢复后仍保持未保存状态，不会自动覆盖磁盘文件。
- 启动时先把清单消费为 `consumed.json`，再恢复内容；即使恢复中途崩溃，也不会在下次启动重放旧会话。
- 恢复窗口 frame、窗口顺序、标签顺序、当前标签、所有选区和滚动位置。
- 会话目录权限为 `0700`，清单和草稿文件权限为 `0600`。草稿未加密，只保存在本机，不会上传。
- 崩溃、强制退出或断电后不保证恢复未保存内容。
- 没有窗口或标签时退出，会清理旧会话，避免下次意外恢复。

## 构建与测试

要求：macOS 14+、Apple 芯片、Xcode 26、[XcodeGen](https://github.com/yonaskolb/XcodeGen)。

编辑内核与布局层是两个本地 Swift Package（`Packages/LineaCore`、`Packages/LineaTextUI`），`xcodegen generate` 会直接引用，无需额外拉取依赖。

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project Linea.xcodeproj \
  -scheme Linea \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build \
  build
open build/Build/Products/Debug/Linea.app
```

运行测试：

```bash
xcodebuild test \
  -project Linea.xcodeproj \
  -scheme Linea \
  -destination 'platform=macOS,arch=arm64'

# 也可以不生成工程，直接跑两个本地包的测试
swift test --package-path Packages/LineaCore
swift test --package-path Packages/LineaTextUI
```

仓库不提交生成的 `Linea.xcodeproj`。CI 在 `macos-15`（arm64）上动态选择最新的 Xcode 26，PR 阶段先运行测试；推送 `v*` 版本 tag 时再生成工程、运行 XCTest、构建 Release arm64 `.app`、使用 Developer ID 签名并开启 hardened runtime，随后公证 `.app` 并 staple；再生成包含 `/Applications` 符号链接的 DMG，对 DMG 签名、公证、staple，最后挂载复验并输出 `.sha256`。tag 构建缺少签名或公证凭据时会直接失败。

## 版本与标签

当前正式版本为 **1.3.3**，版本号遵循语义化版本。`main` 已启用保护分支，禁止直接 push、强制 push 和删除分支，变更必须通过 PR 合并；PR 会运行 LineaCore/LineaTextUI 与 App 测试，推送 `v*` tag 时额外构建 Release、使用 Developer ID 签名并公证、生成 DMG。发布时在通过 CI 的 `main` 提交上创建 annotated tag `vMAJOR.MINOR.PATCH`（本次为 `v1.3.3`）并推送；随后使用该 tag 创建 GitHub Release，并附加 CI 构建的 DMG 与 SHA-256 文件。

## 下载 App

正式版本发布在 GitHub Releases 页面，附件是由 CI 构建、Developer ID 签名并经 Apple 公证的 `Linea-1.3.3-macos-arm64.dmg` 和对应的 `Linea-1.3.3-macos-arm64.dmg.sha256`；也可以在 Actions 页面下载最近一次 CI artifact。

下载后建议先校验 SHA-256：

```bash
shasum -a 256 -c Linea-1.3.3-macos-arm64.dmg.sha256
```

安装步骤：

1. 双击 DMG，把 `Linea.app` 拖入 `/Applications`，然后推出磁盘映像。
2. 直接打开 `Linea.app`。DMG 与其中的 App 均已签名、公证并 staple，首次启动无需右键或修改系统设置。
3. 如系统仍提示无法验证，请先确认 DMG 的 SHA-256 与 Release 附件一致，不要对来源不明的应用绕过 Gatekeeper。

### 签名与 Gatekeeper

- 发布产物使用 Developer ID Application 证书签名，开启 hardened runtime 并带安全时间戳；`.app` 与 DMG 都提交 Apple 公证并 staple 票据，离线首次启动也可通过 Gatekeeper 校验。
- 可用以下命令复核下载的产物：

```bash
codesign --verify --deep --strict --verbose=2 /Applications/Linea.app
xcrun stapler validate /Applications/Linea.app
spctl --assess --type execute --verbose=4 /Applications/Linea.app
```

- 如产物校验失败，请从 GitHub Releases 重新下载；不要通过全局关闭 Gatekeeper 来规避提示。

## 已知限制

- 首版只支持 UTF-8；打开不是合法 UTF-8 的文件会报错。
- 不包含语法高亮、文件树、插件、项目工作区、自动换行或主题切换。
- 不恢复全屏、最小化状态；只恢复普通窗口 frame 和会话内容。
- 行号 gutter、视口布局与绘制由自建引擎完成；字号可变但同一字号下行高固定，无自动换行。10 万行加载、多光标与长行行为已纳入自动化测试，发布前另行做人工性能验收。
- 多光标组合输入只在主选区显示 marked text，其余光标在提交时随文本平移；与 1.0.2 行为一致。
- 崩溃、系统强制结束进程或断电不属于会话恢复保证范围。
- 使用 Developer ID 签名并经 Apple 公证；首次打开无需右键或修改系统设置。当前不支持自动更新。签名证书有效期至 2027-02-01，续期后需要重新更新 CI secrets 并发布新版本。

## 验收清单

在 Apple 芯片 Mac 上使用 CI 产物逐项检查：

- [ ] 多个窗口、多个标签、当前标签、所有光标和滚动位置在正常退出/重启后恢复。
- [ ] 已修改文件和未命名文档恢复后仍为未保存状态，磁盘文件未被自动覆盖。
- [ ] 编辑期间 `Application Support/Linea/Session` 不产生新快照；正常退出后才写入。
- [ ] 关闭未保存标签的 Save / Don't Save / Cancel 三条路径。
- [ ] 文件被外部修改后，保存时出现 Overwrite / Reload / Cancel；文件缺失时可另存或重建。
- [ ] ⌘D、⌃⌘G、⇧⌘L、⌘L、⌘+点击、Esc 和多光标连续输入、删除、方向键行为正确。
- [ ] 多光标数量与剪贴板行数相等时按行分发粘贴，行数不匹配时保持整段粘贴；⇧Return 在行首/行中/行尾都改为逻辑行尾换行。
- [ ] 多光标编辑一次撤销能恢复整次输入；撤销/重做后光标仍保持多个。
- [ ] 查找、替换、下一个/上一个匹配可用。
- [ ] ⌘+ / ⌘- / ⌘0 可缩放字号，重启后仍保持；缩放不改变选区与文档内容。
- [ ] 单光标与多光标下的中文输入法组合输入可用，或已记录限制。
- [ ] 约 10 MB / 10 万行文本可打开、滚动、编辑、退出保存和恢复；记录行号与滚动响应。
- [ ] DMG 可挂载，根目录包含 `Linea.app` 和指向 `/Applications` 的符号链接；`.app` 为 arm64、版本 1.3.3/build 13、最低系统版本 14.0，Developer ID 签名与 hardened runtime 校验通过，图标在 Dock/Finder 中正确显示。
- [ ] `.app` 与 DMG 的 `xcrun stapler validate` 均通过，`spctl` 评估为 accepted。
- [ ] `.sha256` 校验通过。
- [ ] 从浏览器下载（带 `com.apple.quarantine`）后首次打开正常，无需右键“打开”或修改系统设置。
- [ ] 重启后 `consumed.json` 和旧的 session 目录被清理。

## 许可证

Linea 以 **GPL-3.0** 发布，完整文本见 [LICENSE](LICENSE)。
