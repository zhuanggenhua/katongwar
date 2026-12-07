# 安装、MCP 与可复现工具

## 分享包内容与依赖

核心使用 Python 3.11+、Pillow、Git 和本地 [pixelart-mcp](https://github.com/light-vp/pixelart-mcp)。这个 MCP 直接编辑 PNG，不要求付费像素编辑器，不运行生图模型。包内带安装器和实际 stdio MCP 客户端，第三方源码和运行环境首次联网安装，避免把本机路径、游戏素材、付费软件或未核对的第三方源码一起分发。

整套图生图换装需要宿主提供可用的参考图编辑工具；包不含模型、API 密钥或服务额度。缺少该能力时仍可做原图检查和 MCP 原生像素修补；大范围换装如实说明能力缺口，不把文字描述调用说成图生图，也不自动换用别的收费服务。

| 项目 | 用途 / 处理方式 |
| --- | --- |
| `bootstrap_tools.py` | 在指定工具目录拉取固定 MCP commit、创建独立 venv、安装固定 Python 依赖，输出 `server.json` 和通用 MCP 配置示例 |
| `mcp_client.py` | 真实 `initialize → tools/list → tools/call`；白名单读取，候选目录内写入，保存回执和图像预览 |
| `atlas_tools.py` | alpha 正确查看、格位与稀疏改动验证、真实时间轴预览、带哈希保护的 PNG 安装 |
| `perfect_pixel.py` + TS 适配器 | 可选：高分辨率生图的固定整数网格整理，需要 Node/npm，不能修正人体结构 |
| Aseprite / LibreSprite | 可选：查看、编辑和保存原生时间轴；不是核心工具的依赖 |

此包不改宿主的全局 MCP 设置。若宿主已暴露合适的像素 MCP，优先复用；否则下面的 stdio 客户端可在本轮直接使用。需要长期注册时再按宿主文档合并生成的 `mcp-client.example.json`，不覆盖用户原配置。

## 一次安装

下面 `<skill>` 是这个 skill 解压后的目录，`<tools>` 是任意独立工具目录，路径可带空格。

```text
python "<skill>/scripts/bootstrap_tools.py" --root "<tools>"
```

安装器会打印 runtime Python 的完整路径。后续用这份 Python 运行脚本，记为 `<python>`，避免给用户系统 Python 安装依赖。固定版本：MCP SDK `1.30.0`、Pillow `13.0.0`、pixelart-mcp commit `391c5d58465067d072180ca5c4416b278a3a304f`。安装器只在新建依赖仓库初次 checkout；已有版本或源码被改过时拒绝 reset / 覆盖。

需要可选 PerfectPixel 时：

```text
python "<skill>/scripts/bootstrap_tools.py" --root "<tools>" --perfect-pixel
```

这只额外取 [FrameRonin](https://github.com/systemchester/FrameRonin) 中两份固定 blob，并验证 Git blob SHA。源码保持原样；`perfectPixel.ts` 内标注其算法源为 [theamusing/perfectPixel](https://github.com/theamusing/perfectPixel)。Node/npm 单独从本机已有安装读取，运行时用固定 `tsx@4.20.6`；网络限制或 API 限流时如实说明，原生像素微调不依赖这条可选路径。

## 稀疏坏帧修复

1. 把当前纹理复制到本轮候选目录为 `source.png`；可信原图另留备份。复制字节，不复制引擎 GUID。
2. 填写规格与坐标。`assets/mcp-calls.example.json` 对应示例规格的 32px 格，只是调用格式，不能原样套给别的角色。
3. 运行 MCP：

```text
"<python>" "<skill>/scripts/mcp_client.py" --server "<tools>/server.json" --root "<trial>" --calls "<trial>/calls.json" --log "<trial>/mcp-log.json"
```

Windows PowerShell 执行带引号的程序路径时，在开头加 `&`。所有命令都传实参，不把 JSON 当 shell 转义。需要读取候选目录外原图时加 `--read-root "<原图目录>"`；`path` / `dest_path` 的相对路径均按 `--root` 解析，写入仍只能在候选目录。

可先加 `--list-tools "<trial>/tool-schemas.json"` 查看实际 schema。客户端只开放本次验证过的 PNG 读、建图、复制区域和像素绘制操作；不接受未经路径校验的嵌套 batch。MCP 拒绝或超时后保留已执行回执，检查候选现场再重试，不能假设工具调用原子回滚。

示例工具的函数参数需要包在 `params` 内，这由客户端完成：

```json
{"tool":"pixel_draw_pixels","params":{"path":"candidate.png","pixels":[{"x":42,"y":14,"color":"#e9b867"}]}}
```

`pixel_copy_region` 的 `mode="replace"` 包括透明像素，适合清理旧错误和重放修补区域；`over` 是 alpha 合成，不能擦掉原有像素。复制正常帧的局部仍需检查其方向、袖口、拇指与柄的接触，不能自动把同一手形贴到不同朝向。

## 图集工具

```text
"<python>" "<skill>/scripts/atlas_tools.py" inspect --image "<trial>/source.png" --spec "<trial>/spec.json" --out "<trial>/inspection"
"<python>" "<skill>/scripts/atlas_tools.py" verify --before "<trial>/source.png" --after "<trial>/candidate.png" --spec "<trial>/spec.json" --out "<trial>/verification.json"
"<python>" "<skill>/scripts/atlas_tools.py" preview --before "<trial>/source.png" --after "<trial>/candidate.png" --spec "<trial>/spec.json" --out "<trial>/preview"
"<python>" "<skill>/scripts/atlas_tools.py" onion --image "<trial>/candidate.png" --spec "<trial>/spec.json" --out "<trial>/onion.png"
```

原检查图 / 报告默认不覆盖；要重做明确加 `--overwrite` 或选择新目录。`inspect --protect <文件...>` 会记录消费者哈希，复制到规格的 `protected_files` 后由 `verify` 检查。

规格字段：

- `grid`：原始完整网格；包含空格，不能因为生成缺帧就修改原行列。
- `frames`：不规则矩形可用 `[{"id":"walk-0","rect":[0,0,32,40]}]` 替代 `grid`。
- `allowed_frames`：允许改变的帧 ID。省略时为全图；`[]` 为全部冻结。
- `allowed_regions`：进一步限制局部 `frame + rect`。省略才允许整帧改变，坐标相对于该帧，全部采用左上原点。
- `preserve_occupancy`：默认保留空 / 非空格；植物等明确要求相同可见占位时可加 `preserve_bboxes: true` 或帧 ID 列表。不要用包围盒自动归一化角色身体。
- `binary_alpha` / `clean_transparent_rgb`：按实际像素规范选择；不要替半透明画风强行选二值。
- `palette_subset`：局部修补可启用；全套新配色通常关闭。`max_colors` 是项目自己的颜色预算，示例数值不是硬标准。
- `protected_files`：`[{"path":"relative.meta","sha256":"…"}]`，相对路径按规格文件所在目录解析。
- `timeline`：真实动画帧序与每张持续毫秒数；不从网格推测。预览不会模拟引擎 Transform / 特效曲线。

`onion` 使用 `timeline.frames` 的播放顺序和原格位。每次核对一个动作，输入各格需使用相同尺寸和锚点。输出 PNG 逐行列出当前帧、红色前帧叠图和蓝色后帧叠图。循环动作在 `timeline` 里填 `"loop": true`，首尾会互为相邻帧。两格动作也可以用这张图核对唯一的帧间变化。

确认已授权替换、回退点已按项目规则建立后：

```text
"<python>" "<skill>/scripts/atlas_tools.py" install --candidate "<trial>/candidate.png" --target "<game>/character.png" --report "<trial>/verification.json" --expected-sha "<验证报告中的 before_sha256>"
```

安装器只写一个 PNG，拒绝候选与成功报告不符、当前目标已变更或受保护文件漂移。它不代办 Git 提交、创建原图备份或修改元数据，必须先遵守当前项目的回退与授权规则。

## 可选固定网格整理

```text
"<python>" "<skill>/scripts/perfect_pixel.py" --input "<trial>/frame-hires.png" --output "<trial>/frame-native.png" --grid 64 80 --tool-root "<tools>"
```

`64 80` 仅为格式示例，填写原单格逻辑尺寸。输入应是一个完整格位的图生图结果，而非任意自动裁切人物；缩放在整个格位上建立整数工作网格。采样后记录原尺寸、工作尺寸、输出相位 / 居中偏移；如果裁掉可见像素会停止。再次人工比对身体大小、脚底和杆尾，不能因目标画布正确就认为姿态或身高正确。

## 可选编辑器与边界

[Aseprite CLI / Lua](https://www.aseprite.org/docs/cli/) 与 [LibreSprite](https://github.com/LibreSprite/LibreSprite) 的 JavaScript 脚本接口不同；不要把基于 Aseprite Lua 的 MCP 直接指向 LibreSprite。付费 Aseprite 由使用者提供合法可用安装，LibreSprite 可按上游发布页安装；不为本 skill 强制下载 GUI 或启动可见窗口。

本 skill 的核心 MCP 不需要它们。若使用原生工程交付，先检查当前编辑器版本的批处理能力，重新导出 PNG 后核对可见像素、alpha 和时间轴；导出成功不代表动作自然。第三方工具的再分发许可由各自上游决定，本压缩包仅包含自己的文档、适配器和安装脚本。

## 包内自检

```text
"<python>" "<skill>/scripts/smoke_check.py"
"<python>" "<skill>/scripts/smoke_check.py" --server "<tools>/server.json"
"<python>" "<skill>/scripts/smoke_check.py" --server "<tools>/server.json" --tool-root "<tools>"
```

只用临时目录里的合成小图，覆盖空格保留、局部冻结、alpha / 纯 RGB 变化、消费者漂移、过期写入拒绝、GIF 时间轴，以及选配的真实 MCP stdio 和 PerfectPixel 适配；不触碰游戏资源。
