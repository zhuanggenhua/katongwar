---
name: siege-handoff
description: 攻城战场与2D地形原型当前进度、最新方向、已否定方案、已知环境信息与换机交接指南。
metadata:
  type: doc
  status: 实施中
---

# 攻城与 2D 地形原型 · 任务与换机交接文档

更新日期：2026-12-10（换电脑交接版）。新会话开始工作前请直接通读本文件。

---

## 一、当前方向与核心目标（最新口径）

1. **玩法方向微调**：从传统大军团《全面战争》逐步向 **《战锤 40K：战争黎明 2》式的小队战术 RTS** 靠拢（小队指挥 + 地形高差/掩体/据点争夺），仍坚持 **纯 2D 固定正交视角 + 单方向侧向左右翻转角色（LayerLab Character Maker）+ LayerLab 卡通平涂粗轮廓画风**。
2. **现阶段首要验证目标**：先把 **纯地形 + 高低差坡道/石阶 + 可站人石质城墙** 做到视觉过关、一眼能读懂地形层次，**暂不硬塞建筑群**（建筑后续做成独立预制体按需摆放）。
3. **当前已验证的画面与空间要求**：
   - **视角拉高**：以俯瞰大地形、读清路线与高差为主（`zoom ≈ 0.65–0.72`）。
   - **禁止三条直路**：严禁再做三条笔直分叉土路，优先单条自然弯曲道路或有机路线。
   - **可站人石质城墙**：直接基于已下载的免费素材换皮为 LayerLab 卡通平涂风（已有初步成品 `assets/fortifications/lb_fortress/`，墙顶可并排站两列兵、中央双开木门、两侧棱堡、后方登墙石阶）。
   - **2D 高台 + 坡道/石阶参考基准（用户最新发图确认）**：参考 **Tiny Swords** 高台做法——
     - 高地是**整片规则/阶梯状大草坪台地**，边缘带一圈粗描边草穗垂边；
     - 高台正面是一整排**垂直石崖壁立面**；
     - 上下通路做成**嵌入石崖壁里的宽石阶**，与低地材质/明度拉开反差（如低地沙土/浅地 vs 高台绿草），小队插旗守高台、敌军沿石阶冲坡。
4. **城镇交互分离（见[决策 0011](../../../decisions/0011-battle-siege-separation-2d-ortho.md)）**：日常城镇功能（客栈、铁匠铺、征募、任务等）收归大地图 UI，战场不要求与城内日常界面一致。

---

## 二、已完成工作与仓库内已有资产

### 1. 已下载并入库的免费 2D 参考素材（位于 `参考素材/`）
- `参考素材/craftpix-net-504452-free-village-pixel-tileset-for-top-down-defense.zip`（1.62 MB）：俯视防御村庄瓦片集，含 6 帧开合双开木门、木栅栏墙、道路与地形参考。
- `参考素材/craftpix-net-749505-free-medieval-fortress-top-down-pixel-minigame-kit.zip`（1.06 MB）：俯视中世纪要塞素材包，含可站人石城墙、棱堡、城门、完整拼接参考图 `Tiled_Map.png`。

### 2. 已有的 LayerLab 原厂素材（`assets/world/` & `assets/character_maker/`）
- 完整解包了 `assets/source_packages/LayerLab/2D Minimal World - Forest Village.unitypackage`（385 张 PNG，已按 `tiles/nature/buildings/props/shadows/particles` 分类）。
- **已验证的纯 LayerLab 地表叠加规律**（参考 *Better Jev Wins* 与 `creek_village.gd`）：
  1. 底层草地：`Forest_Field.png` + `creek_meadow.gdshader`
  2. 暖色平涂土路：`Forest_Road.png` + `creek_street.gdshader`（`paved = false`）
  3. 石板路：`Cobblestone.png` + `creek_street.gdshader`（`paved = true`），只铺在土路或广场节点上。

### 3. 本阶段已落地的演示场景与脚本
- [scenes/craftpix_style_demo.tscn](../../../../scenes/craftpix_style_demo.tscn) + [tools/build_craftpix_style_demo.gd](../../../../tools/build_craftpix_style_demo.gd)：用纯 LayerLab 素材 1:1 换皮复刻 CraftPix 村庄关卡的风格验证场景（用户认可比旧版好看，但需要换成可站人的石城墙、去掉杂乱建筑并拉高视角）。
- [scenes/fortress_terrain_demo.tscn](../../../../scenes/fortress_terrain_demo.tscn) + [tools/build_fortress_terrain_demo.gd](../../../../tools/build_fortress_terrain_demo.gd)：基于 CraftPix 中世纪要塞换皮生成的 LayerLab 风格可站人石城墙（`assets/fortifications/lb_fortress/`）+ 无建筑 + 单条弯曲土路 + 拉高视角 + 实验土坡。
  - **现状评估**：石城墙本身画风与比例方向正确；但**棱堡与主墙接缝/色差、后方登墙石阶衔接**还需修顺，**右下角孤立小土坡像“浮空抹茶蛋糕”完全不及格**，需改造成 Tiny Swords 式整片高台石崖 + 嵌入式石阶。
- `scenes/siege_battlefield.tscn` / `scenes/siege_battle.tscn` / `tests/siege_v1_tests.gd`：攻城机制层与 9 套自动化测试（`siege_v1`、`battle`、`command`、`crossing`、`reference_river`、`creek_village`、`walled_town`、`hero`、`native_animation`）均保留且在 Godot 4.6.1 下全通。

---

## 三、已被明确否决的方案（严禁重复踩坑）

1. **严禁手绘 SVG**：任何可见美术素材、城墙、地形、预览图均不得用 SVG 或 SVG 栅格化凑数。
2. **严禁脏/噪点厚涂风 AI 地表贴图**：如旧版 `siege_mud_apron_decal.png`、`siege_mud_tile.png`、`siege_cobble_tile.png`、`siege_ridge_ledge_a/b.png` 等厚涂脏贴图，与 LayerLab 干净平涂粗轮廓风严重割裂。
3. **严禁旧版“大平绿草 + 25 间零散小屋 + 三条笔直分叉土路”构图**：即旧版 `siege_battlefield.tscn` v1–v4 与 `siege_ortho_approved_v1.jpg`，已被反复否决。
4. **严禁做孤立小块“漂浮土坡饼干”**：高台必须做成整片台地 + 垂直石崖立面 + 嵌入式石阶。

---

## 四、已知环境与协作规范

1. **Godot 引擎路径注意**：
   - `project.godot` 与 `Run.cmd` / `RunTests.ps1` 中写的是 `Godot 4.7.2`，但原开发机实际可用二进制为 **Godot 4.6.1**（`C:\Gamedev\Godot\Godot_v4.6.1-stable_mono_win64\Godot_v4.6.1-stable_mono_win64_console.exe`）。换新电脑后请先核对本机 Godot 路径。
2. **Codex 模型分工规范（已写入全局 `codex-sol-high/SKILL.md`）**：
   - **`gpt-6.1-sol` + `high` 推理**：用于**搭建场景/地图**、**没有设计稿的情况下实施整个 UI** 等前端视觉搭建类任务。
   - **`gpt-6.1-terra` + `high` 推理（默认）**：用于**后端逻辑**、**简单重复性工作**、**修 bug**、**UI 调整**、**场景微调**。
   - 换电脑后如需继续同步该路由习惯，请确认新机全局 skill `~/.gemini/config/skills/codex-sol-high/SKILL.md` 与之一致。

---

## 五、换电脑后的直接下一步

1. 在新电脑 `git pull` 拉取最新 `main`，确认本机 Godot 可执行文件路径。
2. 基于 [scenes/fortress_terrain_demo.tscn](../../../../scenes/fortress_terrain_demo.tscn) 与 `assets/fortifications/lb_fortress/`，使用 **`gpt-6.1-sol` (high)** 或手工/素材拼接推进下一版纯地形场景：
   - 用 **Tiny Swords 式整片高台草坪 + 粗描边垂边草穗 + 垂直石崖壁 + 嵌入式宽石阶** 替换掉当前违和的右下角小土坡；
   - 修顺 `lb_fortress` 城墙棱堡与主墙接缝、色差及登墙石阶接口；
   - 场景地形与高差视觉彻底过关后，再把房屋/据点做成独立预制体按需摆放，并进入小队 RTS 战斗玩法与战斗视频验证。
