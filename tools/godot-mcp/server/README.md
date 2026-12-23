# 两个 Godot 工程的共享 MCP

入口为 `node server.cjs`，通过标准输入输出提供八个工具。每次调用都须明确传 `project`。项目由本机登记，调用方不能传入工程目录、后端命令、任意脚本或进程号。保留已有 MCP 服务的独立入口。

## 安装和维护

使用 Node.js 22.16 以上版本和 Godot 4.7.2 stable。在本目录执行 `npm ci --ignore-scripts`。依赖版本记录在 `package-lock.json`。Node 22.17 的内置 SQLite 会在 stderr 发出实验特性提示，stdout 只传 MCP 消息。`node server.cjs --version` 可核对服务版本。

默认读取同目录的 `projects.local.json`，也可以由启动者通过 `GODOT_PROJECTS_CONFIG` 指定绝对路径。改本机配置后重启服务。配置示例中的路径需换成本机真实绝对路径。

```json
{
  "version": "4.7.2",
  "godot": "<Godot 主程序绝对路径>",
  "legacy": "<旧版 MCP 的 build/index.js 绝对路径>",
  "live": "<实时 MCP 可执行文件绝对路径>",
  "projects": {
    "forest": { "path": "<ForestLegions 根目录>", "main": "res://scenes/walled_town_session.tscn" },
    "xubodang": { "path": "<蓄波挡根目录>", "main": "res://app/loading.tscn" }
  }
}
```

Windows 直接启动引擎本体，传入 `_console.exe` 时自动选用旁边同名 `.exe`，使取消操作只针对当前检查进程。旧 MCP 和实时后端只在查询相关能力时使用。清单由各工程独立维护，位置为 `tools/godot-mcp/manifest.json`。

```json
{
  "id": "forest",
  "main": "res://scenes/walled_town_session.tscn",
  "actions": [
    { "name": "east_march.flank", "description": "检查 F3 侧翼增援", "scene": "res://scenes/east_march.tscn", "script": "forest.gd", "dependencies": [] }
  ]
}
```

本版要求 `project.godot` 的 application 主场景是显式 `res://` 文本场景路径。拒绝重定向、目录穿越、隐藏路径及额外的 `project.binary`、`override.cfg`。每次读取清单均核对项目别名、入口、场景及相对清单目录的脚本。改清单或用例后下一次调用直接生效。

## 调用顺序

| 工具 | 除 project 外的参数 | 返回或限制 |
| --- | --- | --- |
| health | 无 | 工程真实路径、入口、用例名、指纹、CLI 版本、当前检查和实时编辑器状态 |
| describe | backend 选 project、live、legacy，query 为名字片段，refresh 可选 | 精确名称返回输入签名。空查询最多 30 项。project 返回预演签名。legacy 缓存 30 秒，可强制刷新，入口时间戳或工程指纹变化时失效。live 每次新建连接 |
| inspect | kind 选 project、scene、resource、find、editor、tree | project 读清单。scene 可传 path，默认主场景。resource 须传 path。find 可传 query。editor 读已打开场景，tree 读当前编辑场景树 |
| batch | items 为 1 至 8 个 inspect 的子参数，可选 failFast | 只在外层选项目，顺序执行。逐项返回 succeeded、failed 或 skipped。检查 failed 数量 |
| preview | action | 仅校验并签发 90 秒票据，限本连接和指定用例 |
| check | action、ticket，可选 requestId、async、timeoutMs | 默认同步，推荐异步。超时默认 35000 毫秒，范围 100 至 120000 毫秒 |
| job | jobId | 返回进度、耗时、结果、诊断和日志路径。作业失败时 MCP isError 为 true |
| cancel | jobId | 向所属进程请求取消，最多等 2 秒，仍运行时继续查 job |

例如，先调用 `preview`，传 `{"project":"xubodang","action":"classic.round"}`。再把原参数和票据用于 `check`，附上 `"async":true` 和客户端生成的唯一 `requestId`。按返回的 `jobId` 调用 `job`，直到终态。重复发送同一次请求时保持原请求号、票据、项目、动作和超时值不变，已登记的请求返回原作业。独立运行须重新预演并换请求号。省略请求号会自动生成，首次响应丢失时无法凭原参数去重。

## 判定与边界

- 服务使用 `--headless --path … --script res://tools/godot-mcp/… --fixed-fps 60 --quit-after 700 --log-file … -- --no-mcp`。用例可以打印 `CHECK_PROGRESS {"phase":"…"}`，最终须打印唯一一行 `CHECK_RESULT` 加空格和 JSON。结果必须包含 `project` 真实根目录、与清单一致的 `action` 名称及 `scene`（主场景用例可传 `main`）。如有 `main` 须与配置一致，`ok`、`passed` 如存在必须为 true。引擎须以 0 退出，无 ERROR、WARNING 和泄漏诊断。脚本自行断言业务结果。
- 检查前再次核对 CLI 完整版本、工程配置、清单、主场景、用例场景、脚本和清单登记的额外依赖指纹。可选的 `dependencies` 数组接受工程内 `res://` 开头的 `.gd` 和 `.tscn` 路径。指纹不覆盖整个工作区及未登记的间接依赖。要求信任本机配置、工程、清单和脚本。脚本与自动加载代码仍具备普通 Godot 进程权限。服务没有编辑器写入、通用转发、执行任意脚本、模拟桌面输入或抢焦点接口。
- 离线 scene 只解析文本声明，最多返回 150 项，不展开实例、继承或运行时节点。资源只读元数据和散列。搜索跳过隐藏目录、链接和 node_modules，最多扫描 50000 个条目，返回 100 项。
- 实时接口面向 zeegzoog 0.17.0。原始项目目录、主场景、编辑器引擎版本必须匹配。查询场景前后在同一客户端再次核对，插件版本、构建、协议或身份变化时丢弃结果。CLI 回退不能代表编辑器在线。后端没有稳定的编辑器进程 ID，无法证明同一工程同一版本在两次采样之间没有重启。编辑器离线不妨碍独立无界面检查。
- 同机、同用户、同一个系统临时目录下的服务通过 SQLite 互斥。每个工程仅允许一个本服务检查运行，其他独立工具不受此锁约束。日志和作业摘要在系统临时目录的 `godot-projects-mcp-v1` 下。接纳新作业时分批回收启动超过 24 小时的终态记录与对应日志。临时目录被系统清空后无法续查。正常断开会取消所属检查。服务异常退出后，若记录的子进程仍在则保留占用并报告 orphaned，退出后标为 interrupted。仅检测 PID 存活，复用 PID 时可能保守地延迟释放。不会接管或终止其他服务的孤立进程。
- 结构化错误含 `error`。常见的 `STALE_OR_WRONG_PROJECT` 需重新预演，`REQUEST_CONFLICT` 表示请求号与原参数不符，`BUSY` 可先查 health.active。作业失败时用 log、diagnostics 和 diagnosticCount 核对。

## 验证

- `npm test` 在系统临时目录创建两个最小工程，启动两个独立 SDK 客户端，实跑 Godot 检查。实时错误分支使用模拟响应。测试结束后关闭客户端并清理本次隔离目录。
- `node verify-projects.cjs` 使用登记的正式工程和真实后端检查用例、结果及隔离性。`node verify-projects.cjs --live` 单独核对两个已打开主场景的实时编辑器。

设计参考了 [CoplayDev 的实例登记](https://github.com/CoplayDev/unity-mcp/blob/aa5fc638d623f56178d50329d9ad8c541a57fe66/Server/src/transport/plugin_registry.py)、[请求重发](https://github.com/CoplayDev/unity-mcp/blob/aa5fc638d623f56178d50329d9ad8c541a57fe66/MCPForUnity/Editor/Services/Transport/Transports/StdioBridgeHost.cs)、[Unity-Skills 的预演](https://github.com/Besty0728/Unity-Skills/blob/df9563a11376df958c501e1a3914edc6eb540df5/SkillsForUnity/Editor/Skills/Core/SkillRouter.DryRun.cs)和[任务快照](https://github.com/Besty0728/Unity-Skills/blob/df9563a11376df958c501e1a3914edc6eb540df5/SkillsForUnity/Editor/Skills/Core/BatchJobSnapshots.cs)。本工具独立实现，不依赖 Unity。
