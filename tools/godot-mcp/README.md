# 异世界生活的 MCP 检查

在 Codex 选用 `godot_projects`，每次调用都传 `project="forest"`。执行前通过 [manifest.json](manifest.json) 核对目标用例。该用例从东门原型场景启动，发送 F3，确认侧翼增援、双方命中、协同命中、暂停和正常离场。正式主场景仍为 `res://scenes/walled_town_session.tscn`。原有调试桥及其许可证保持不变，用例传 `--no-mcp` 跳过旧的 9090 端口。

1. `health` 确认工程，`describe` 用 `backend="project"`、`query=""` 列出用例。
2. `preview` 传 `action="east_march.flank"`，核对路径和入口，取得 90 秒有效的单次票据。
3. 同一连接的 `check` 传相同工程和动作，附上 `ticket`、新 `requestId` 和 `async=true`。断线重发时沿用原请求和请求号。
4. 用 `job` 和返回的 `jobId` 观察进度和结果。只在终态为 `succeeded` 且结果属于预期工程和动作时判定通过。

## 共用服务和换机

主目录为本机 `$CODEX_HOME/tools/godot-projects-mcp`。两款游戏共用一次注册，机器绝对路径只保存在主目录的 `projects.local.json`。本目录的 [server](server/README.md) 是可恢复的源文件快照。不要在游戏目录里安装 npm 依赖。改公共工具后，先在主目录运行 `npm test` 和 `node verify-projects.cjs`，再用 `node release.cjs --publish` 核对旧快照并发布两份。只运行 `node release.cjs` 可以检查一致性。

新电脑取得任一项目后，按以下顺序准备工具。

1. 准备 Node 22.16 或以上版本、Godot 4.7.2 stable。需要实时读取时准备与工程插件对应的 [zeegzoog 0.17.0](https://github.com/zeegzoog/godot-mcp/releases/tag/v0.17.0) 可执行文件。旧后端仅用于查询旧工具签名。
2. 将本目录的 `server` 文件夹复制到用户工具目录并命名为 `godot-projects-mcp`。已有安装时先比对 `release.json`，保留本机配置和已有定制，两个项目只装一份。在新工具目录执行 `npm ci --ignore-scripts`。
3. 按[共享配置示例](server/README.md)创建 `projects.local.json`，仅登记本机存在且可信的项目。先用指定版本的 Godot 无界面导入一次，生成类缓存。日常运行游戏无需安装 Node 或启动 MCP。
4. 在主目录执行 `codex mcp add godot_projects -- (Get-Command node.exe).Source (Resolve-Path ./server.cjs).Path`。已有同名服务时先用 `codex mcp get godot_projects --json` 核对，避免重复登记。新建连接后用 `health` 确认主场景和工程路径。两个项目都登记后可以运行完整联调。

## 编辑器和用例边界

- 编辑器桥接插件随工程保留，版本 0.17.0，许可证为 `addons/godot_mcp/LICENSE.zeegzoog`。保持服务端与插件版本匹配。已关闭 `runtime_on_play`，普通 F5 不额外注入此插件的运行时桥。
- `inspect` 的 `editor` 和 `tree` 用于实时读取。离线可检查场景声明、资源元数据和固定用例。工具发现不授予调用外部工具的权限。
- 仅运行经过审阅的项目。用例会执行本地代码。清单列出关键依赖，改动任何其他相关脚本时也应重新预演。后台逻辑测试不代替实机画面、输入命中或性能验收。诊断日志在系统临时目录。
- `.gdignore` 保持本目录在游戏资源导入范围外。开发用例由服务通过 Godot 的 `--script` 入口显式加载。
