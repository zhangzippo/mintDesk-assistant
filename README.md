# MintDesk 薄荷

macOS 菜单栏桌宠。拖动角色移动位置。点击菜单栏「薄荷」查看连接、试播通知、静音、切换常驻显示或退出。收到任务完成事件时立即弹出气泡，播放约 4.85 秒的庆祝动作。提醒由桌宠窗口显示，不写入 macOS 通知中心。

公开仓库只包含源码和原创示例猫。原角色的图标、贴图、帧数据和安装包不在仓库中。没有私有素材时，构建脚本自动选择示例猫，可验证通知、窗口和插件功能，示例动画只用于测试。

```sh
./build.sh
./test.sh
./dmg.sh
```

输出目录为 `dist/`。使用有权使用的本地素材时，请在 `Assets/` 放置 Mint.frames、Alpha.zip、Stretch.zip、Details.frames、Breath.frames 和 MintDesk.icns。使用 `./build.sh --demo` 可强制构建示例版。以下动画和图标说明针对完整素材版。

## 0.8.0 内部试用版

当前源码使用从原图裁出的 macOS 应用图标，试播菜单保留 12 个动作，跳过编号 10。01–04 的播放时长延长至原来的约 1.5 倍。应用内置 MintDesk Local 0.3.0 和 Remote 0.4.0。详细验证见 [远端安装测试](Docs/RemoteVSIX.md)。

## 前往任务

点击「前往任务」后，薄荷等待目标窗口确认获得焦点再关闭气泡。失败时会在原气泡提示原因，可点击重试或从菜单栏重新打开。成功后继续显示队列中的下一条通知。试播消息没有实际目标。

- **VS Code SSH** 由 MintDesk Local 为每个窗口分配随机标识，随通知一起保存在本机。点击时，收到这条通知的窗口通过 `workbench.action.focusWindow` 请求前台，再用 `window.state.focused` 确认。无需依靠任务标题，也无需为此路径开启辅助功能。窗口关闭或重载后，原标识失效。多窗口同时监听同一远端会话日志时，定位以最先收到并处理的通知为准。
- **本机 VS Code** 优先按工作区根目录名唯一匹配 Local 窗口。同名时提示，避免误切。未匹配的本机通知及旧版 Local 的 SSH 通知，会尝试用 macOS 辅助功能匹配标题并核对前台窗口。首次使用该兼容方式时，系统可能要求在「隐私与安全性 → 辅助功能」允许 MintDesk。
- **Codex App** 仍通过 `codex://threads/` 打开对应会话。VS Code 仅定位已打开的窗口，不会重建 SSH 连接或更改窗口里的对话和终端标签。

Local 将临时窗口标识、进程号和本机根目录名的 SHA-256 摘要保存在当前用户的 `~/Library/Application Support/MintDesk/Focus`。SSH 窗口不保存目录名或摘要。应用点击后创建一次性空文件，扩展只执行固定的聚焦命令，不读取文件中的参数。没有额外端口。更新 Local 后如窗口仍运行旧代码，待任务空闲时重载一次。

## 安装与更新

退出旧版，打开 MintDesk-0.8.0-macOS.dmg，把 MintDesk.app 放入“应用程序”并启动。应用已内置 MintDesk Local 0.3.0。启动薄荷、启动正式版 VS Code 或点击菜单栏「薄荷 → 检查并更新 Local 扩展」时，会通过本地 VS Code CLI 检查默认配置下的已安装版本。缺失时直接使用内置 VSIX，低版本才更新，安装后重新查询版本。不会自动重载窗口。使用自定义配置文件时，请确认该配置已启用 Local。手动卸载 Local 后，下次检查会重新安装。

在受信任的 Remote SSH 窗口中，Local 默认自动检查运行中的 Remote。检测到旧版或两次未发现命令时，会校验随 Local 发布的 VSIX，并交由 VS Code 在当前连接安装。已报告相同或更高版本的窗口跳过安装。若升级后仍在运行旧版，请等任务结束后执行 Developer: Reload Window。关闭窗口后停止监听。

## 使用

请阅读 [首次启动说明](Docs/首次启动.txt)。应用在 Apple 芯片和 macOS 26 上构建，使用临时签名，未经 Apple 公证。运行无需单独安装 Node.js 或 Python。若不希望在受信任的 SSH 主机上自动部署 Remote，请在启动前将 VS Code 用户设置 `mintdesk.autoInstallRemote` 设为 `false`。

在 VS Code 输出面板选择 MintDesk Remote 查看检查记录，或执行「MintDesk: 检查并更新 Remote」。可在用户设置关闭 mintdesk.autoInstallRemote。自动安装遵循工作区信任及 VS Code 管理策略，不会自动重载窗口。命令不可见可能也表示扩展被禁用，遇到提示请检查 SSH 扩展列表。命令面板「MintDesk: 测试远程通知」可测试消息通道。薄荷状态栏以最近一次心跳为准。

## 机制与限制

本地的 Sources/LocalWatch.swift 和远端的 remote/watch.js 分别增量读取当前用户 CODEX_HOME/sessions 或 ~/.codex/sessions 的 rollout JSONL，按 session_meta 判别客户端，按 task_complete 和 turn_id 去重。跳过历史记录、取消和子代理。每 1.2 秒读新增数据，约每 3 秒发现新文件。事件表示一轮回复结束，不能保证任务成功。依赖当前日志格式，不覆盖不写本地会话日志的云任务、自定义未传入扩展宿主的路径或启动前结束的任务。

远端扩展通过 VS Code 命令转发任务名、会话标题（若可用）、来源、时间与散列标识，另有每 15 秒的心跳。不会转发提示词和回复。Mac UI 扩展写入 ~/Library/Application Support/MintDesk/Inbox，应用读完移除事件。无额外端口或后台 SSH 进程。关闭远程窗口将停止该窗口监听。关闭应用后扩展仍可能缓存事件，重启仅显示五分钟内的远程事件。

## 开发

使用 Xcode Command Line Tools、Swift 和 Python 3 构建。Node.js 18+ 仅用于运行扩展测试。修改 Remote 时需同时递增 Local 版本以便分发嵌入的 VSIX。

## 应用图标

构建时将 Assets/MintDesk.icns 复制到应用资源目录，Info.plist 使用 CFBundleIconFile 指向该文件。无需原图即可构建。若需重新裁切，在安装了 Pillow、NumPy 的 macOS 上运行 `python3 Tools/icon.py "原图路径.jpg"`。脚本使用宽 2800、高 3970 的原图，按左上角坐标 (350, 158) 裁切 1300 × 1300 像素的头像。原始壁纸未打包。

## 动画播放

Assets/Mint.frames 保存原始视频 599 帧，每帧为 4 字节小端长度和独立透明 WebP 数据。Pet.swift 在后台串行预解码 12 帧，使用 CADisplayLink 按原视频时间轴提交图层更新。播放结束恢复待机呼吸。可用 defaults read local.mintdesk.assistant lastPlayback 查看上次试播原版动画提交的帧数和时长，用 defaults read local.mintdesk.assistant last_celebrate 查看庆祝动作。此计数并不测量屏幕物理刷新。

## 待机与互动

角色宽高缩小约 15%，通知卡片尺寸保留。将鼠标移到角色上显示薄荷色轮廓光，仅使用系统光标。通知窗口独立定位，上方空间不足时改在人物下方显示，移动到透明边缘恢复默认光标。拖动达到 4 pt 后显示握手并移动窗口，松手不会触发点击。收通知时优先播放庆祝动作，通知气泡仍显示 10 秒。菜单「试播动作」只播放动画，不产生通知或声音。仅通知模式下，试播结束后自动隐藏。

| 编号 | 动作 | 触发 |
|---|---|---|
| 01 | 托掌迎宾 | 启动或恢复常驻 |
| 02 | 闭眼点头 | 待机轮换 |
| 03 | 双爪左右摆 | 点击身体，与伸懒腰交替 |
| 04 | 摸头笑 | 点击头部 |
| 05 | 猫耳抖动 | 待机轮换 |
| 06 | 眨眼 | 每轮呼吸结束前一次，试播时连眨两次 |
| 07 | 打瞌睡 | 待机轮换 |
| 08 | 任务完成庆祝 | 收到通知 |
| 09 | 待机呼吸 | 4 秒循环 |
| 11 | 闭眼轻晃 | 待机轮换 |
| 12 | 伸懒腰 | 点击身体，与双爪左右摆交替 |
| 13 | 原版完整动画 | 在菜单中试播 |

待机首次间隔 8 秒，随后间隔 12 或 16 秒。Sources/Motion.swift 编排原帧和新增局部动画，Pet.swift 负责手势、光标和播放，Accents.swift 管理庆祝、摸头和打瞌睡的装饰。Assets/Breath.frames 是 40 帧待机呼吸。Assets/Details.frames 存放眼睑、猫耳和三组过渡帧。构建时仅对应用内的副本应用 Assets/Alpha.zip 中的透明度修正和 Assets/Stretch.zip 中的 95 帧手套修正，保留原始 Mint.frames。常规构建无需图像处理依赖。若需重新生成，安装 Pillow 和 NumPy，依次运行 `python3 Tools/retouch.py prepare` 与 `python3 Tools/expressions.py`。呼吸动作由 Tools/breath.py 单独生成。

构建后检查动画、透明区域命中和装饰清理：

```sh
swiftc -module-cache-path .cache Sources/Motion.swift Tests/main.swift -o .cache/motion-test
.cache/motion-test
swiftc -module-cache-path .cache Sources/Pet.swift Sources/Motion.swift Sources/Accents.swift Sources/Frames.swift Tests/Pet/main.swift -o .cache/pet-test
.cache/pet-test
```

## 通知标题

来源行显示 VSCode SSH。会话标题通过 session_meta.id 对应 CODEX_HOME/session_index.jsonl 最新的 thread_name，不使用首条提示作为替代。远端任务名优先取工作区配置 mintdesk.taskName，其次解析 window.title 的固定前缀，再回退到工作区名或目录。旧远端仍能发提醒，需在对应远端安装新版 mintdesk-remote.vsix 才能携带标题。本地 0.1 接收端兼容。测试命令只检查索引可读性，不把其他会话的标题当作当前任务。

## 0.3.0 终端提醒

Remote 0.4.0 延续 0.3.0 的终端提醒。请在 SSH 窗口检查 Remote 是否生效，并启用 Shell Integration。

仅 Remote SSH 窗口里启用了 Shell Integration 的 VS Code 集成终端。直接执行以下任意一条命令，参数不限，没有最短时长。终端收到结束事件就会发出提醒，消息下方显示工作区任务名。非零退出码也表示结束，不代表成功。

- `sting trial grade` → 任务评分结束
- `sting trial run` → 任务试跑结束

使用 onDidEndTerminalShellExecution，无额外轮询，不记录参数或终端输出。仅匹配命令行开头的上述三个单词。脚本内部、别名、后台进程、tmux 内部和断开连接期间的任务无法可靠追踪。串联命令按整个 shell 命令行结束事件计时。原有 Codex 通知仍保留“完成啦！”。

## 气泡

每条通知显示 10 秒。移入气泡暂停，移出继续。点击 × 或计时到期关闭当前通知，再按顺序显示下一条。

## 窗口测试

在工程目录运行下列命令，仅检查源码和临时测试目录，不发布应用。

```sh
mkdir -p .cache
swiftc -module-cache-path .cache -typecheck Sources/*.swift
swiftc -module-cache-path .cache Sources/WindowFocus.swift Tests/Focus/Probe.swift -o .cache/focus-probe
node Tests/Focus/check.js .cache/focus-probe
swiftc -module-cache-path .cache Sources/WindowFocus.swift Sources/Target.swift Tests/Queue/main.swift -o .cache/queue-test
.cache/queue-test
```
