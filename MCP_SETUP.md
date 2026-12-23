# 本机 MCP

当前共享入口为 [godot_projects](tools/godot-mcp/README.md)。显式指定 `forest`，通过 `health` 确认工程。编辑器桥版本 0.17.0，按工程路径推导端口，和下面的 9090 运行时桥相互独立。

## 保留的旧入口

- Codex 配置：`E:\zhanggenhua\codex\config.toml`。
- Godot MCP：`E:\zhanggenhua\codex\tools\godot-mcp\build\index.js`，本机 npm 包 3.1.0；提供工程 / 场景 / 脚本检查及运行时工具。
- 已把 GODOT_PATH 更新到 `D:/GodotEngine/Godot_v4.7.2-stable_win64_console.exe`。
- 已在原允许目录 `J:/GodotProject` 后追加 `E:/zhanggenhua/temp/project`，保留原有项目。
- LibreSprite MCP 原本已配置：`E:/zhanggenhua/codex/tools/pixel-mcp`，本轮没有改动。
- 原有快手 Godot3 专用 MCP 保留，不指向或套用到这个 Godot4 项目。

项目 autoload 名称为 `McpInteractionServer`，入口 `scripts/mcp_bridge.gd`。仅 Debug 构建且没有 `--no-mcp` 时，加载原版 `mcp_interaction_server.gd`，监听 `127.0.0.1:9090`。同时只运行一个使用该端口的测试项目。

第三方桥接源保持原样。桥接 MIT 许可在 `addons/godot_mcp/LICENSE`；开关逻辑属于本工程。

本轮 Codex 内已连接的旧 Godot MCP 进程仍缓存 4.5 和旧允许目录；本轮验证通过新建独立 stdio MCP 连接，实际返回版本 4.7.2 并完成主工程运行、交互、截图和性能查询。持久配置会供后续重新建立的 MCP 会话读取；没有把修改配置等同于当前旧进程已热重载。

无需为玩原型手工启动 MCP，`Run.cmd` 会启动游戏。无窗口测试使用 `RunTests.ps1`，不监听桥接端口。

3D 会战用 `Run3D.cmd` 单独启动，正常试玩默认关闭运行时桥接，避免和 2D 的 9090 端口冲突。需要 MCP 操控 3D 时，退出占用该端口的实例，再执行 `Run3D.cmd --mcp`。编辑器和其他 MCP 配置仍共用此工程。
