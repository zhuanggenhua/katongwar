# 东门位图来源

## 当前接入 · 横向东门首段

2026-12-04用户明确“要做成左右的地图，开始吧”后继续本轮。可用来验证城门局部，不代表用户已认可美术或完整城镇已经完成。原 LayerLab 地面、建筑与角色保留。

- `east_gate_masonry.png`：724×2172 RGBA，内置 `image_gen` 编辑生成，原件为 `E:/zhanggenhua/codex/generated_images/01a2309c-877d-78e2-8e96-b9dca9e50e13/exec-1660946f-6698-4047-ab49-4d5c9c27a9c0.png`。实际输入为下方历史候选 `exec-5eeae8b1...png`（编辑对象）和 `assets/world/Tower_01.png`（原厂风格参考）。固定南北墙端之间留左右贯通的透明门道，不设置跨门墙顶。`city_gate.tscn` 与 `east_curtain.tscn` 均从此母图用 Godot AtlasTexture 裁取，不另绘接缝。
- `east_gate_barrier.png`：887×1774 RGBA，内置 `image_gen` 生成，原件为 `E:/zhanggenhua/codex/generated_images/01a2309c-877d-78e2-8e96-b9dca9e50e13/exec-124093bf-78a3-48a3-8964-073484fa914a.png`。实际输入为上述固定石墙和原厂 `Tower_01.png`。独立侧向木门，关门显示、开门收起；固定石体不变，未制作开关动画。透明区域由生成工具提供，未用手绘SVG或代码绘制位图。
- 墙段使用母图 `y=98..336` 同相位切片，每段七片，实际长度499.8世界单位；九个驻位半幅164，加52高度投影及20端部净距，需要实体墙段至少472长。四个完整墙段可驻九人；地图边缘截断段只作墙身。测试检查每个驻位地面投影在自身墙段内；没有修改射界豁免来掩盖门柱遮挡。
- `exec-9ba92481-ae14-4fae-93bf-23a35d8c1435.png` 的窗状桥拱不符合左右通路，已退回，没有导入项目。

参考职责：《要塞：十字军东征》[官方手册](https://steamcdn-a.akamaihd.net/steam/apps/40970/manuals/Stronghold_Crusader_HD_Manual_-_English.pdf#page=23)用于核对城门、连续墙体与驻守规则；尚未解包《要塞》本体，不宣称已目视核验其参考截图。Hero Fighter v0.7城堡原分件重建图已实际查看，只参考墙面、墙顶及门洞分层；其地图尺寸、斜向构图及美术没有照搬，解包PNG与代码均未导入。实际项目素材及裸图由Terry核看，最终全幅实机截图保存在项目外本次会话输出。

## 历史候选 · 当前场景不引用

以下为上一轮记录。用户中途要求先找到并解包Hero Fighter时装配暂停，不能作为已通过声明。

- `east_curtain.png`：内置 `image_gen` 生成，源文件 `E:/zhanggenhua/codex/generated_images/01a2309c-877d-78e2-8e96-b9dca9e50e13/exec-69aa7f8d-2546-406c-98ef-69f83d3429ef.png`，724×2172、RGBA。要求：与原厂粗轮廓平涂一致、南北向墙道、外侧向右、宽空墙顶、可拼接端部、透明底、无文字/梯子/人物。场景使用同母图AtlasTexture切片，不由SVG转换而来。
- `east_gate_states.png`：内置 `image_gen` 生成门楼两态图后再去除背景，源文件 `E:/zhanggenhua/codex/generated_images/01a2309c-877d-78e2-8e96-b9dca9e50e13/exec-4903c748-ce6e-4ae1-a5a2-09ef713f9dda.png`，1774×887、RGBA。要求同一门楼开/关状态、同尺度/轮廓、透明空门洞。但实机复核发现门洞朝向与横向道路不一致、南侧接墙截断，**本候选被退回，不得以功能测试通过视为美术通过**。
- 初稿 `exec-1d876860-e4ad-4a4b-8916-9b9b80abc1d5.png` 含半透明底色，未作为实际引用文件。
- 后续 `exec-5eeae8b1-ded0-4542-82ed-3403940d6282.png` 为另一种双门柱/横向空通路样件，停留在生成目录，未接入正式工程、未验收。

实际上传给生成工具的画风输入：`assets/world/Tower_01.png`、`Down_01_Ivory.png`、`Roof_01_Red.png`；最后一次样件另上传第一张生成的墙道。原角色未重绘。外部Hero Fighter截图此前只作目视构图参考，没有上传给上述生成调用。

用户新指令后的原游戏只读解包位于会话输出 `outputs/HeroFighter_v0.7_只读解包/`，不在此工程内；该包的原始PNG与反编译输出未导入项目。后续样件应先据实际原游戏的部件/透视/障碍关系复核，再接入和验收。

## 本轮采用的生成提示词原文

固定石体（内置图片编辑，真实透明底）：

```text
Precise object edit of image 1. Keep ONLY the LEFT open gateway as a single centered portrait sprite. Delete the entire right closed-state example. For the remaining left gateway, REMOVE both wooden door leaves and hinges so it is just the TWO simple sandstone wall end blocks separated by a generous fully transparent horizontal road passage. Preserve the top wall extending vertically upwards and the bottom wall extending downwards, the broad walkway top, side face, warm beige stone, thick brown outlines and projection EXACTLY as the left example. Do not connect the top and bottom masonry over the opening. No arch, roof, bridge, tunnel, text, ladders, stairs, decorations, characters or ground. We need a simple open-topped gate between two curtain-wall ends, viewed from above southeast. The wall extends vertically through the canvas and the ground passage extends unobstructed LEFT TO RIGHT. The transparent separation between upper and lower masonry must be about one third of the object's total height, wide enough for a 3-person-deep formation. Both connector ends at image top/bottom should end on matching straight horizontal cuts suitable for vertical tiling with the supplied original strip. Neutral simple flat cel shading matching the LayerLab tower reference, no realistic texture. Output a SINGLE static masonry gateway body with no moving parts at all on genuinely transparent alpha.
```

独立木门（内置图片生成，真实透明底）：

```text
Create ONE isolated game sprite on transparent alpha: the CLOSED WOODEN GATE BARRIER that fits into the transparent gap between the upper and lower stone wall ends in reference image 1. Output ONLY the wooden door barrier, NO stone whatsoever. Match reference camera, warm gold brown wood, simple wide planks, thick dark brown outlines and flat LayerLab cel shading. Orientation critical: the barrier's long horizontal-ground span is NORTH TO SOUTH (vertical on the canvas); it blocks travelers going LEFT TO RIGHT. We see its EAST face as a narrow oblique side-facing wooden surface, not a broad front-facing door facing the bottom edge. Shape a tall narrow parallelogram-like wooden barrier with its screen-ground baseline running straight vertically, a slim visible top edge, dark cross braces and metal hinge bands. No surrounding floor, no ground shadow, no masonry, no arch, no roof, no characters, no text, no moving leaves, no perspective vanishing point. The panel must be a separate modular component which will be hidden when the gate opens; source gateway stone body remains exactly fixed. Portrait canvas with transparent margins. A simple wooden gate seen from the RIGHT SIDE, aligned with the north-south curtain wall's east-facing side.
```
