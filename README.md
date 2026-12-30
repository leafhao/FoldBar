<p align="center">
  <img src="docs/AppIcon.png" width="96" height="96" alt="FoldBar 应用图标">
</p>

<h1 align="center">FoldBar</h1>

<p align="center">把不常用的菜单栏图标收进第二行，给刘海旁边的常用图标留出空间。</p>

<p align="center">
  <img src="docs/FoldBar.png" width="264" alt="FoldBar 下拉栏实机截图，四个应用图标横向排列">
</p>

<p align="center">macOS 27 · SwiftUI + AppKit · 中文界面</p>

<p align="center">
  <strong><a href="https://github.com/leafhao/FoldBar/releases/latest/download/FoldBar.dmg">下载最新版 FoldBar.dmg</a></strong>
  · <a href="https://github.com/leafhao/FoldBar/releases">全部版本</a>
  · <a href="https://github.com/leafhao/FoldBar/releases/latest/download/FoldBar.dmg.sha256">SHA-256</a>
</p>

FoldBar 常驻在 Mac 菜单栏。点击向下箭头，选中的应用会出现在箭头下方的浮动栏里。再点一次箭头就能收起。下拉栏每行最多放 12 个图标，空间不足时自动换行。

例如，你可以把聊天工具、截图工具和远程桌面放进 FoldBar。点击下拉栏中的图标时，FoldBar 只请求临时显示该图标，其余已折叠的图标保持收起。获得相应 App 的控制权限后，FoldBar 会等系统应用新的布局，再尝试打开原生菜单。

> [!IMPORTANT]
> 本版本在 Apple Silicon 的 macOS 27.3 上验证。折叠依赖系统私有框架，系统升级可能影响可用性。上游已记录 [macOS 27.4 Beta 1 拒绝折叠请求的情况](https://github.com/consolelabs/hidden/blob/953039c6adad57511e92c75c08844f406993a96f/hidden/Features/StatusBar/Engine/Native/NativeVisibilityBridge.swift)。其他系统版本请先查看[兼容性说明](#兼容性与已知限制)。

[构建与安装](#构建与安装) · [第一次使用](#第一次使用) · [操作速查](#操作速查) · [权限与隐私](#权限与隐私) · [常见问题](#常见问题) · [开发与验证](#开发与验证)

## 构建与安装

### 用 DMG 安装

1. [下载 FoldBar.dmg](https://github.com/leafhao/FoldBar/releases/latest/download/FoldBar.dmg)。如果已安装，先按住 ⌥ 右键点菜单栏箭头，选择“退出 FoldBar”。
2. 双击 DMG，把左侧的 FoldBar 拖入右侧的「应用程序」文件夹，再推出磁盘映像。
3. 从「应用程序」启动 FoldBar，无需安装 Xcode 或 Python。更新会保留分组和偏好设置，部分应用控制权限可能需要重新确认。

**系统要求**　请使用运行 macOS 27 的 Apple 芯片 Mac。DMG 中的程序同时包含 arm64 和 x86_64，最低系统版本为 27.0。[Apple 的 macOS 27 兼容机型](https://support.apple.com/en-us/127255)均使用 Apple 芯片。Intel Mac 和 macOS 26 缺少受支持的运行环境。

**首次打开**　当前发行包使用临时签名，未经 Apple 公证。如果 macOS 提示无法验证开发者，请先核实下载来源和校验值，再按 [Apple 的指引](https://support.apple.com/zh-cn/102445)在「系统设置 → 隐私与安全性」中确认是否打开。校验失败时请勿运行。

从[同一个 Release](https://github.com/leafhao/FoldBar/releases/latest) 下载 DMG 和对应的 `FoldBar.dmg.sha256` 后，可在下载目录检查文件完整性。

```sh
shasum -a 256 -c FoldBar.dmg.sha256
```

### 从源码构建

已验证的构建环境为 Xcode 27.3、macOS 27.3 SDK 和 Apple Silicon。请安装完整的 Xcode，首次使用先打开 Xcode 完成组件安装。构建不需要下载 Swift 包。

在终端运行以下命令。

```sh
git clone https://github.com/leafhao/FoldBar.git
cd FoldBar
./build.sh
```

脚本会生成应用图标、编译 Swift 和 Objective-C 源码，最后对 `.build/FoldBar.app` 签名并验证。首次安装时运行下面的命令，在 Finder 中将选中的应用拖入“应用程序”，然后从那里启动。

```sh
open -R .build/FoldBar.app
```

- **更新已有版本**　先按住 Option 右键点击箭头，选择“退出 FoldBar”，再替换应用。分组和偏好设置保存在本机，更新无需清空配置。
- **Xcode 装在其他位置**　执行 `DEVELOPER_DIR="/实际路径/Xcode.app/Contents/Developer" ./build.sh`。该设置只影响这一次构建。
- **代码签名**　默认使用本地临时签名。重新编译后，macOS 可能要求重新确认应用控制权限。也可通过 `SIGN_IDENTITY` 指定钥匙串里可用的签名身份。脚本不执行公证或发布。

## 第一次使用

1. 在 FoldBar 的“图标栏”页面搜索并勾选两三个不常用的应用。顶部预览会显示选中的图标，点击预览中的图标可以移出。
2. 点击“折叠并预览”。选中的应用从顶部收起，下拉栏会打开。之后修改勾选会立即生效。
3. 点击下拉栏里的应用图标。获得相应 App 的控制权限时，FoldBar 会尝试直接打开原生菜单。未授权时，请再点一次顶部临时出现的目标图标。
4. 在“设置”中按需开启大图标、悬停展开或登录启动。默认鼠标离开下拉栏 5 秒后收起，可选 1、3、5、10、20 秒或“从不”。

**想沿用原来的排列？** 如果 FoldBar 能读取系统菜单栏布局，先暂停折叠，按住 ⌘ 在菜单栏中拖动 FoldBar 箭头，把想收起的应用放在箭头左侧。打开设置，点击“按箭头左侧分组”，检查结果后再启用折叠。这是一次性导入，之后移动箭头不会自动改写分组。系统项目需要单独勾选。导入时至少有一块显示器需要能完整显示图标，否则可以直接手动勾选。

## 操作速查

| 操作 | 效果 |
| --- | --- |
| 左键点箭头 | 展开下拉栏，再点一次收起 |
| 左键点下拉栏图标 | 先将图标临时恢复到顶部，再尝试触发应用默认操作，例如打开菜单、显示窗口或切换开关 |
| 右键或按住 Control 点下拉栏图标 | 临时恢复顶部图标并请求应用显示菜单。若需要发送右键点击，会先核对目标。无法确认时提示手动操作 |
| 按住 ⌥ Option 点下拉栏图标 | 跳过自动点击，临时显示顶部图标，适用于需要手动操作的应用 |
| ⌃ Control + ⌥ Option + B | 在鼠标所在屏幕打开下拉栏，已打开时收起 |
| 右键点箭头 | 打开设置并将窗口带到最前面，已最小化的窗口会自动恢复 |
| 下拉栏展开时按 ⌘ + 逗号 | 打开设置。收起后释放这个快捷键 |
| ⌥ Option + 右键点箭头 | 打开菜单，可暂停折叠、重新启用或退出 |
| 点击下拉栏外部 | 收起下拉栏，保留分组 |
| 重新打开 FoldBar.app | 找回设置窗口 |

**收起下拉栏**只把第二行关掉。**暂停折叠**会把原来的图标交还系统显示，并保留勾选。**清空**会移除全部选择。

### 状态角标

下拉栏打开时约每秒刷新一次，收起后停止刷新。将指针悬停在图标上可查看识别到的状态详情。

- 电池和 WattDeck 显示本机剩余电量。Wi-Fi 显示开关状态，无法据此判断网络是否连通。声音显示当前输出音量或静音状态，部分外接设备不提供音量读数。
- 获得相应 App 的控制权限时，FoldBar 会从第三方菜单栏按钮的文字中识别系统代理、TUN、传输速率、百分比和 Itsycal 日期。例如，同时开启系统代理与 TUN 时，角标显示“双开”。速率角标省略了每秒的单位后缀，悬停可查看完整单位。
- 应用只通过图像表达状态、未提供可读文字或格式不匹配时，仅显示图标。

## 权限与隐私

| 功能 | 所需权限或读取范围 |
| --- | --- |
| 手动勾选、折叠、下拉栏和快捷键 | 无需辅助功能或录屏权限。通过系统提供的运行中应用列表获取名称和图标 |
| 识别实际菜单栏项目、按位置导入、尝试直接打开菜单 | 读取布局需要访问系统菜单栏。直接操作第三方菜单栏按钮需要对应 App 的控制权限 |
| 状态角标 | 通过 IOKit、CoreWLAN 和 CoreAudio 读取本机电量、Wi-Fi 开关和输出音量。读取第三方按钮文字需要对应 App 的控制权限，完整提示文本不会显示或保存 |
| 等待原生菜单关闭 | 比较窗口编号、所属进程、层级、位置和大小，不采集窗口画面 |
| 显示麦克风和摄像头使用状态 | 通过 CoreAudio 和 CoreMediaIO 读取设备活动状态，不采集音视频 |
| 登录启动 | 默认关闭，开启后由 macOS 管理登录项 |

### macOS 27.3 的按应用授权

1. 右键点击箭头，勾选要折叠的应用。底部显示当前已获准的数量。数字只统计已选、能在本机找到的第三方应用。标为“手动”的项目仍可折叠。
2. 点击“申请授权”，立即查看本次申请名单和每项进度。FoldBar 只向系统请求仍缺少许可的所选 App，不申请控制整台 Mac。约 1.6 秒后若没有进展且 FoldBar 仍在前台，会自动打开“系统与 App 保护覆盖”。也可直接点“打开系统设置”。
3. 在系统设置中点 FoldBar 右边的 ⓘ。若某个 App 尚未添加，点“+”后按住 ⌘ 多选，一次添加。如果找不到 FoldBar，点列表下方“+”，从“最近请求”中选择 FoldBar，再点“选取 App”。
4. 如果 App 已在列表里且显示“先请求许可”，启动该 App 后可回到 FoldBar 点它旁边的“单独请求”。这会向系统请求该 App 的许可并尝试读取它的菜单栏入口，不会点击图标。是否弹窗及授权时长由系统决定。
5. 返回 FoldBar 会立即检测授权状态。引导窗口打开后的前 90 秒会自动检查，也可点“重新检测”。“稍后再说”会关闭引导，未授权的项目仍可手动操作。授权允许控制相应 App，范围大于单个菜单栏图标，请只选择自己信任且需要操作的应用。

授权后如有必要，按住 ⌥ 右键点箭头，先暂停再启用折叠，让 FoldBar 重新识别按钮。只授权特定应用时，系统可能不允许访问菜单栏布局，部分原生菜单仍需手动打开。较早的 macOS 27 版本使用旧的辅助功能设置。详见[苹果关于设备控制权限的说明](https://developer.apple.com/cn/news/?id=oqng0zjk)。

偏好设置保存在本机的 `com.longfeihao.FoldBar` 域中。应用不上传图标、窗口信息或设置，也不包含联网更新和遥测模块。

## 兼容性与已知限制

- **按应用分组。** 同一应用标识下的多个图标会一起收起。对于 Orca 这类由内置菜单栏程序提供图标的应用，FoldBar 会沿用原来的勾选和主应用图标，折叠和点击对应实际提供图标的进程。如果系统按 App 授权，请为列表中显示的菜单栏程序（如 Orca Menu Bar）授权。其他独立辅助进程可能单列。
- **菜单仍由原应用绘制和定位。** 左右键是否有不同效果取决于应用本身。FoldBar 会根据目标应用及其辅助进程的窗口变化判断菜单是否关闭。检测到菜单关闭后自动收回图标。若未检测到菜单，自动点击后预留约 6 秒，手动操作预留约 10 秒。自绘面板可能无法识别。
- **系统项目有额外限制。** 可选电池、蓝牙、显示器、输入法、声音、Wi-Fi 和屏幕镜像。仅对系统原本已显示的项目生效。时钟和控制中心保留。
- **设置中标为“位置受限”的应用。** macOS 27 可能隐藏在 `/Applications` 及其子目录以外运行的第三方菜单栏图标，包括 `~/Applications` 中的 App 和单独运行的辅助程序。即使取消勾选，这些图标也可能被系统隐藏。如果无法单独显示，请退出该应用，把支持迁移的应用移到系统的 `/Applications` 后重新启动。保留勾选即可从下拉栏临时打开，取消勾选可让它常驻顶部。
- **验证图标位置。** 可以读取系统菜单栏时，FoldBar 会在当前屏幕确认图标。只有单个 App 权限时，会重新读取该 App 的菜单栏按钮及位置，无法完全判断遮挡。无法单独显示时会给出提示，其他图标仍保留原来的折叠设置。没有控制权限时请手动点按顶部图标，空间不足时可查看系统的 «。
- **系统可能额外隐藏图标。** 折叠期间，专注模式、正在播放、实时活动、部分辅助进程或从其他目录运行的应用可能消失。点击时钟打开通知中心也可能受限。需要时暂停折叠即可。详见 [Hidden Bar 的系统限制记录](https://github.com/consolelabs/hidden/blob/953039c6adad57511e92c75c08844f406993a96f/docs/macos27-known-limits.md)。
- **开会时保持折叠。** FoldBar 只给箭头着色，设备图标由 macOS 显示。橙色表示麦克风使用中，绿色表示摄像头使用中，左橙右绿表示两者同时使用。设备使用期间每秒复查一次，停止后移除相应提示。悬停或打开设置可查看文字状态。系统原生折叠可能隐藏标明使用者名称的菜单栏提示，FoldBar 仅显示设备类型。需要查看系统原始提示时，可按住 ⌥ 右键点击箭头并暂停折叠。该机制不检测屏幕共享。

## 常见问题

| 现象 | 处理方法 |
| --- | --- |
| 刘海旁边找不到箭头 | 按 ⌃⌥B 打开下拉栏，再按 ⌘, 打开设置。也可以重新打开应用。找到箭头后，按住 ⌘ 将它拖到靠右的位置 |
| 列表中有不带菜单栏图标的应用 | 未授权时列表会包含运行中的候选应用。只勾选确实有菜单栏图标的项目，或授权后暂停折叠并刷新 |
| 已勾选的图标没出现在下拉栏 | 检查应用是否正在运行。应用退出后，FoldBar 保留选择，等它再次启动 |
| 点下拉图标后，顶部只出现了一个图标 | 请点顶部临时出现的图标。手动模式通常预留约 10 秒，检测到弹出菜单时会延后收回 |
| 点击后没有反应或想手动操作 | 按住 ⌥ 再点下拉栏图标，然后直接操作顶部图标。应用重启后，也可以暂停并重新启用折叠来刷新按钮 |
| 重新构建后无法直接打开菜单 | 检查系统隐私设置中获准的应用是否为当前安装版本，并重新确认授权 |
| 权限提醒出现时箭头被挤进 « | FoldBar 会保持折叠，但系统提示仍可能占用刘海右侧的空间。按 ⌃⌥B 可打开下拉栏。按住 ⌘ 把箭头拖到靠右的位置，有助于保持入口可见 |
| 会议中静音后箭头仍为橙色 | FoldBar 显示设备是否仍被应用使用。会议软件静音时也可能保持麦克风输入，释放麦克风后橙色会消失 |
| 系统升级后出现“系统未允许折叠” | 记录 macOS 完整版本、构建号和提示中的错误码。请求失败或超时时，FoldBar 会释放限制并恢复显示 |

要停用 FoldBar，可先在设置中关闭登录启动，再退出应用。要卸载，将“应用程序”中的 FoldBar 移到废纸篓即可。本地偏好设置会保留，方便以后重新安装。

## 开发与验证

### 打包与自动发布

每次向 `main` 推送，[GitHub Actions](https://github.com/leafhao/FoldBar/actions/workflows/release.yml) 都会依次运行三组测试、编译两个架构、生成 DMG、只读挂载并检查架构、签名、版本和安装快捷方式。检查通过后发布 GitHub Release，再下载两份附件复核。打包依赖只在构建环境中安装。

正式更新请同时递增 `Resources/Info.plist` 的版本号和构建号。每个版本首次发布使用 `v版本号`，同版本的新提交使用 `v版本号-build.提交短哈希`。重跑同一提交会校验已有附件，保留原文件。README 顶部的下载链接始终指向最新发布版。

本地打包需要 Xcode 27.3 或兼容的更新版本、Python 3.11 以上版本和网络连接。以下命令仅构建和校验，在 `.build/release/` 生成 `FoldBar.dmg` 和 `FoldBar.dmg.sha256`。

```sh
./Scripts/package.sh
```

### 源码结构

| 路径 | 职责 |
| --- | --- |
| [Sources/main.swift](Sources/main.swift) | 应用入口、状态栏箭头、鼠标事件与设置窗口 |
| [Sources/Shelf.swift](Sources/Shelf.swift) | 下拉栏布局、多屏定位、重复点击和移出收起 |
| [Sources/Settings.swift](Sources/Settings.swift) · [HotKey.swift](Sources/HotKey.swift) | 设置界面与快捷键注册 |
| [Sources/Controller.swift](Sources/Controller.swift) | 应用生命周期、折叠与恢复、临时显示单项 |
| [Sources/Policy.swift](Sources/Policy.swift) | 计算可见项目，处理异步请求的替换、取消与过期回调 |
| [Sources/MenuReader.swift](Sources/MenuReader.swift) | 读取菜单栏、识别应用并尝试打开原生菜单 |
| [Sources/AccessGuide.swift](Sources/AccessGuide.swift) | 授权进度、系统设置跳转和单项重试 |
| [Sources/MenuAccess.swift](Sources/MenuAccess.swift) | 检查单个 App 的控制权限，汇总尚未授权的目标并生成批量申请 |
| [Sources/PopupTracker.swift](Sources/PopupTracker.swift) | 识别目标进程和辅助进程，读取多屏窗口信息 |
| [Sources/DeviceSymbols.swift](Sources/DeviceSymbols.swift) | 通过箭头颜色显示设备使用状态 |
| [Sources/LiveStatus.swift](Sources/LiveStatus.swift) | 读取本机电量、声音、Wi-Fi 开关和第三方按钮状态 |
| [Vendor/HiddenBar](Vendor/HiddenBar) | 系统菜单栏接口桥接、摄像头与麦克风活动监测 |
| [Scripts/Icon.swift](Scripts/Icon.swift) · [build.sh](build.sh) | 绘制应用图标、打包、签名与校验 |

### 自动测试

在仓库根目录执行以下命令。策略测试独立运行，不会改变当前菜单栏布局。

```sh
mkdir -p .build
swiftc Sources/Policy.swift Tests/main.swift -o .build/tests
.build/tests
swiftc Sources/Policy.swift Sources/MenuAccess.swift Tests/AccessTests.swift -o .build/access-tests
.build/access-tests
swiftc Sources/Policy.swift Sources/DeviceSymbols.swift Tests/DeviceSymbolsTests.swift -o .build/symbol-tests
.build/symbol-tests
```

[测试用例](Tests/main.swift)覆盖受保护项目、会议期间持续折叠、麦克风与摄像头提示及停止通知遗漏、临时显示单项、多屏菜单跟踪、无关窗口过滤、状态文字解析、异步替换、取消、过期回调和失败恢复。[授权测试](Tests/AccessTests.swift)覆盖部分授权、权限撤销、空名单、目标范围和系统设置自动跳转条件。测试只构造申请参数，不申请权限。菜单栏交互还需在真实图形会话中验证。

### 手动回归检查

- 连续点击箭头四次，依次出现展开、收起、展开、收起。下拉栏中只显示选中的图标。
- 右键点箭头和展开后按 ⌘, 都能打开设置。收起后，前台应用仍可使用自己的 ⌘, 快捷键。
- 用其他应用遮住设置窗口，再次右键点箭头，确认设置回到前台并获得键盘焦点。切回其他应用时应能正常遮住设置。最小化设置后再右键，确认窗口恢复到前台。
- 连接外接显示器，将鼠标分别移到两块屏幕上按 ⌃⌥B，确认下拉栏跟随屏幕。
- 点击下拉栏中的一项，确认目标临时回到顶部，其余项目保持收起。分别验证已授权和未授权、仅剩一项、快速切换项目等场景。
- 选用左右键行为不同的应用，分别验证左键、右键和 ⌥ 手动模式。临时显示时打开菜单，确认菜单关闭后图标自动收回。
- 展开下拉栏，调整支持音量控制的设备音量，确认声音角标随之变化。检查无可读状态的应用仍可点击。
- 使用麦克风、摄像头或同时使用两者，确认箭头颜色正确、宽度不变、没有重复的设备图标且应用保持折叠。手动暂停折叠后，设备状态改变不应再次启用折叠。
- 暂停折叠或退出应用，确认原菜单栏恢复。重新启动，确认分组仍然保留。

## 参考项目与第三方许可

下拉栏的交互参考了 [Ice](https://github.com/jordanbaird/Ice) 的 Ice Bar 和 [Ice 2](https://github.com/teddychan/ice-2-macos)。FoldBar 的界面、分组、菜单项查找和状态管理独立实现。

[Hidden Bar](https://github.com/consolelabs/hidden/tree/953039c6adad57511e92c75c08844f406993a96f/hidden/Features/StatusBar/Engine/Native) 提供了 `HBNativeVisibilityShim.h`、`HBNativeVisibilityShim.m` 和 `CaptureActivityMonitor.swift`，基于提交 `953039c`。FoldBar 为设备监测代码增加了独立的麦克风和摄像头状态。这些文件遵循 [MIT 许可](Vendor/HiddenBar/LICENSE)，构建时会将许可文本复制到应用资源目录。
