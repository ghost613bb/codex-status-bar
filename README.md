# 奶龙 Codex 状态栏

在 Mac 上同时跑几个 Codex 任务时，抬头看一眼菜单栏就能知道进度。每完成一个回合，奶龙会举手 **4 秒**，响一声提示音，并显示还有几个会话在运行。错过提醒后，点奶龙 → **最近完成** → 选中任务，就能回到对应的 Codex 桌面会话。

| 空闲 | 思考中 | 用工具 | 待授权 | 已完成 |
| :---: | :---: | :---: | :---: | :---: |
| <img src="assets/milk-dragon/idle.gif" height="64" alt="奶龙眨眼"> | <img src="assets/milk-dragon/thinking.gif" height="64" alt="奶龙托腮歪头"> | <img src="assets/milk-dragon/tool.gif" height="64" alt="奶龙双手交替敲动"> | <img src="assets/milk-dragon/permission.gif" height="64" alt="奶龙举起橙色感叹号"> | <img src="assets/milk-dragon/done.gif" height="64" alt="奶龙举手，身旁出现绿色对勾"> |

## 安装奶龙版

需要 macOS 12 或更高版本、Codex 和 Node.js。从源码构建还需要 Xcode 命令行工具，可用 `xcode-select --install` 安装。会话跳转需要本机安装 Codex 桌面应用。

```bash
git clone https://github.com/ghost613bb/codex-status-bar.git
cd codex-status-bar
./build.sh
mkdir -p "$HOME/Applications"
ditto "build/Codex Status Bar.app" "$HOME/Applications/Codex Status Bar.app"
open "$HOME/Applications/Codex Status Bar.app"
```

首次打开时，应用会把状态脚本装到 `~/.codex/statusbar/`，并把自己的 hook 合并进 `~/.codex/hooks.json`。如果已有配置，首次安装会备份到 `~/.codex/hooks.json.bak-statusbar`。在终端启动一次 `codex`，按 Codex 的信任提示批准本项目的 hook，然后发起一个新任务。以后会话启动时，hook 会自动唤起奶龙。

**桌面端显示「运行中」，什么时候才会显示「用工具」？** 奶龙可以从本机 Codex 数据库识别运行和完成，具体的工具调用与等待授权由 hook 通知。若首次启动提示找不到 Node.js，可在能运行 `node` 的终端执行安装脚本，再完成上述信任步骤。

```bash
node "$HOME/Applications/Codex Status Bar.app/Contents/Resources/install.js"
```

## 多任务提醒怎么读

假设你在两个会话里分别修 API 和跑测试。API 先结束，菜单栏会短暂显示类似 **`api·a1b2c3 已完成 · 1 运行中`** 的提示，随后恢复显示仍在运行的任务。如果两个回合同时结束，奶龙会依次举手，每条提醒各响一次。

- **找回任务**　「最近完成」按时间倒序列出最近 10 个完成回合，显示项目目录名、会话短号和完成时间。同一会话出现多次时，会用回合短号区分。点选带有效会话编号的记录，即可打开对应聊天。
- **静音或隐藏计时**　在奶龙菜单里取消勾选「完成提示音」或「Show timer」。提示音默认使用 macOS 的 Glass，两个开关会分别记住。
- **调整外观**　菜单里可以切换「奶龙」、Accent 和 System。开启 macOS「减弱动态效果」后，奶龙会显示静态表情。按住 ⌘ 拖动图标可以调整它在菜单栏里的位置。

## 本地数据与隐私

状态栏和 hook 在本机处理事件，不向外部服务器发送聊天记录、凭据或状态数据。

| 数据来源 | 用途 |
| --- | --- |
| Codex hook | 从事件载荷中提取会话编号、回合编号、工作目录末级名称和工具名，在 `~/.codex/statusbar/` 下保存状态、计时和最近的完成事件。 |
| `~/.codex/thread_history_1.sqlite` | 只读查询回合编号、顺序、状态与时间。查询不涉及聊天正文或工具输出。 |
| `~/.codex/state_5.sqlite` | 按会话编号查询工作目录，取末级目录名作为已完成任务的项目名。 |

点击完成记录时，应用通过本机的 `codex://threads/<会话编号>` 链接打开 Codex。启用 `CODEX_STATUSBAR_DEBUG=1` 会额外记录事件类型、工具名、权限模式和载荷字段名到本地 `hooks.log`。[安全说明](SECURITY.md)

## 换图与开发

五种状态的素材都在同一目录。想单独换掉举手动作，替换 `done.gif` 和对应的静态图 `done.png`，重新构建并安装即可。其余状态也按同样方式替换。[奶龙素材](assets/milk-dragon/)

`./build.sh` 会构建适用于 Apple Silicon 和 Intel Mac 的应用；`./build.sh --dmg` 还会生成磁盘映像。Swift 状态逻辑、完成提醒队列和 Node.js hook 的测试命令见 CI 配置。[测试命令](.github/workflows/ci.yml) · [贡献指南](CONTRIBUTING.md)

## 卸载

先运行应用内置的卸载脚本，退出状态栏并移除本项目注册的 hook，再将应用拖到废纸篓。

```bash
node "$HOME/Applications/Codex Status Bar.app/Contents/Resources/uninstall.js"
```

如需清理本项目留下的状态脚本和记录，可在确认目录内容后删除 `~/.codex/statusbar/`。

## 致谢与许可

奶龙版基于 KiwiGaze 的 Codex Status Bar，上游沿用了 Mick Cesanek 的 Claude Status Bar 菜单栏与 hook 实现。这是社区维护的 Codex 配套工具，项目代码采用 MIT 许可证。[Codex Status Bar](https://github.com/KiwiGaze/codex-status-bar) · [Claude Status Bar](https://github.com/m1ckc3s/claude-status-bar) · [NOTICE](NOTICE) · [LICENSE](LICENSE)
