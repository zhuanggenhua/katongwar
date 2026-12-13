---
name: siege-handoff
description: 2D城堡防御瓦片集、高地斜坡与左右攻防纯地形原型的最新进度、已验证资产、规范红线与新会话交接指南。
metadata:
  type: doc
  status: 实施中
---

# 2D 城防与地形原型 · 新会话交接文档

更新日期：2026-12-11。新会话开始工作前请先读取本文件与 [system.md](../../../rules/system.md)。

---

## 一、当前核心目标（已锁定，不再加戏）

1. **玩法与视觉定位**：
   - 纯 2D 固定正交视角 + 单方向左右翻转角色（LayerLab Character Maker）+ LayerLab `Forest Village` 粗深棕描边平涂卡通风；
   - 向 **《战锤 40K：战争黎明 2》式小队战术 RTS** 靠拢，日常城镇交互与战场彻底分离（见[决策 0011](../../../decisions/0011-battle-siege-separation-2d-ortho.md)）。
2. **现阶段最纯粹的验证目标**：
   - **一片原厂草地 + 高地与斜坡 + 一排可站人的南北向石城墙（东西向过门 + 侧向吊桥门）+ 几个原厂箭塔（`Tower_01`）+ 单条弯曲东西向土路 + 森林自然收边**；
   - **零民居建筑**（建筑后续单独做预制体再摆），视角拉高读地形（`zoom ≈ 0.65`）。

---

## 二、已就绪的核心素材与资产（全部已入库）

### 1. 官方参考素材包（已直接解压在 `参考素材/` 下，旧的不合适要塞包 `749505` 已删除）
- **城堡防御包（主参考源，含完整 `PSD/` 分层源文件）**：`参考素材/castle_defense/`
  - 石城墙原瓦片集：`参考素材/castle_defense/1.1 Tiles/Tileset2.png`（8×9 格，32×32/格）
  - 高地/土崖/斜坡原瓦片集：`参考素材/castle_defense/1.2 Tiles/Tileset3.png`（8×8 格，32×32/格）
  - 侧向吊桥城门 6 帧动画：`参考素材/castle_defense/3 Animated Objects/S_CastleGate.png`
  - 已组装城墙示范组件：`参考素材/castle_defense/2 Objects/2 CastleWalls/`（21 个）
  - **分层 PSD 源文件**：`参考素材/castle_defense/PSD/`（`Objects.psd`、`Animated_objects.psd`、`Tileset.psd`、`Tileset2.psd`、`Tileset3.psd`）
- **村庄防御包（同作者配套包）**：`参考素材/village_defense/`（同样含 `PSD/`）

### 2. 已完成的 1:1 LayerLab 换皮标准 `TileSet` 资产（`assets/tilesets/`，Godot 4.6.1 136 格验证通过）
- **石城墙瓦片集**：`assets/tilesets/lb_castle_walls_tileset.png`（`1024×1152`，严格 8×9 格、`128×128`/格，1:1 对应 `Tileset2.png`）+ `assets/tilesets/lb_castle_walls_tileset.tres`
- **高地与斜坡瓦片集**：`assets/tilesets/lb_castle_elevation_tileset.png`（`1024×1024`，严格 8×8 格、`128×128`/格，1:1 对应 `Tileset3.png`，顶缘残留白边已清零）+ `assets/tilesets/lb_castle_elevation_tileset.tres`
- **侧向吊桥城门（6 帧）**：`assets/tilesets/lb_side_castle_gate.png`（1:1 对应 `S_CastleGate.png`）
- **LayerLab 原厂世界素材**：`assets/world/{tiles,nature,buildings,props,shadows,particles}`（草地 `Forest_Field.png`、土路 `Forest_Road.png`、鹅卵石 `Cobblestone.png`、原版箭塔 `Tower_01.png`）

### 3. 当前实机演示场景现状（`scenes/fortress_terrain_demo.tscn`）
- **已验证通过的部分**：
  - 南北向可站人城墙（宽木板走道站两列朝右守军 + 左右石垛边墙 + 南端厚石墙立面）+ 侧向吊桥门 + 原厂 `Tower_01` 箭塔 + 草地/单条弯路/森林包边，画风和立体感已经非常统一；
  - 9 组原有回归测试在 Godot 4.6.1 下全通，正式攻城场景与测试均未被改动。
- **当前明确待修问题（根因已查明）**：
  1. 修前场景仍有 `0.25 / 0.5 / 0.75` 混合缩放与手动像素偏移，专项技能已补齐，场景改动待实测。
  2. **右上角高地斜坡下缘与内侧端头被硬切成矩形方框**（漏刷了 `Tileset3` 底部草石过渡格，也未按 `PSD` 分层闭环过渡）；
  3. 左下角箭塔略微被下方树冠遮挡，需上移半格。

---

## 三、已写入规范的硬红线（新会话必须严守）

以下规则均已写入 [system.md](../../../rules/system.md) 与本机全局 `~/.gemini/config/skills/codex-sol-high/SKILL.md`：
1. **严禁靠猜测推进**：需求、方向、镜头、结构或目标参考素材不明确/有冲突时，必须先停下问用户。
2. **2D 原子瓦片 + `PSD` 分层地图铁律**：
   - 开工前必须完整盘点素材包全部目录（尤其是 `PSD/` 分层源文件与 `Objects/` 预制组合件），按原作者图层顺序与组装逻辑做；
   - 地形与模块化城防必须按标准网格 `TileSet` 原子瓦片生成并接入多层 `TileMapLayer` + `Y-Sort`，**严禁拿拼好的地图截图生成超大贴纸硬拼**；
   - 严禁无目标素材纯文字脑补生图，派发给 Codex 时必须显式给出每一类部件的本地参考素材绝对路径；
   - 严禁手绘 SVG。
3. **死锁左右攻防方向**：角色为单方向左右翻转，城墙必须南北向、门洞东西向贯通、斜坡服务左右上下坡。
4. **Codex 两档模型路由（均 `high` 推理）**：
   - **`gpt-6.1-sol` (high)**：搭建场景/地图、无设计稿实施整套 UI、前端视觉搭建；
   - **`gpt-6.1-terra` (high，默认)**：后端逻辑、重复性工作、修 bug、UI 调整、场景微调。
5. **本机引擎路径**：以根目录 `Run.cmd`、`RunTests.ps1` 为准。2026-12-12 已安装 Godot 4.7.2 并通过工程回归，旧 4.6.1 Mono 保留供历史对照。

---

## 四、新会话直接下一步

1. 已接入 [godot-2d-tilemap](../../../skills/godot-2d-tilemap/SKILL.md)，按专项流程执行本次验证。
2. **按新 Skill 用 `gpt-6.1-sol` (high) 精修 `scenes/fortress_terrain_demo.tscn`**：
   - 解析 `参考素材/castle_defense/PSD/Tileset3.psd` 与 `Objects.psd` 确认真实分层与过渡格；
   - 统一草地/高地/城墙的世界网格与标准分层；
   - 彻底修掉右上角高地斜坡的方框硬切收边，左下箭塔上移半格，真 OpenGL 截图复核。
3. 纯地形、高地斜坡与城墙/箭塔彻底定型后，再进入独立房屋预制体与小队战术 RTS 战斗接入。
