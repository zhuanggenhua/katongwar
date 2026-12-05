# 角色、动画与特效网页预览数据合同

权威来源为正式工程的角色场景、AnimationPlayer、原动画库、英雄姿势与特效脚本。导出器在Godot无窗口运行这些实际对象，采样可见绘制部件；网页只播放派生数据，不重写游戏动作或规则。缓存位于`.cache/character_preview/`，可重建且忽略Git。网页源和导出工具在本目录维护。

## 路径与目录

- 网页`/`、`viewer.js`、`style.css`来自本目录。
- `/data/manifest.json`和其他`/data/`资源来自派生缓存根。
- HTTP服务仅绑定127.0.0.1；`GET /api/status`返回`{building,stale,error,generatedAt}`，`POST /api/rebuild`异步重建并返回202，不打开编辑器。

## manifest.json

```json
{
  "schemaVersion": 1,
  "generatedAt": "ISO时间",
  "sourceFingerprint": "摘要",
  "textures": {"tex0": {"url":"/data/textures/tex0.png","width":67,"height":52}},
  "characters": [{"id":"shield_guard","name":"盾剑卫队","kind":"character","source":"res://scenes/units/character_3.tscn","defaultClip":"Idle","clips":[{"id":"Idle","name":"待机","url":"/data/clips/shield_guard/Idle.json","duration":1.8333,"fps":60,"frameCount":110,"loop":true,"origin":"游戏原动作","events":[]}]}],
  "effects": [{"id":"straw_impact","name":"稻草命中","kind":"effect","source":"正式假人Impact","defaultClip":"impact","clips":[]}],
  "combos": [{"id":"hero_sweep","name":"横扫＋刀光＋假人受击","kind":"combo","source":"正式训练场","defaultClip":"sweep","clips":[]}],
  "warnings": [],
  "references": []
}
```

所有对象统一有`id,name,kind,source,defaultClip,clips`。角色至少包括实际四兵种、当前假人、实际大剑英雄及村民／哨兵。原包20段中无Hit／Hurt，Stun标为眩晕源动作；项目新作`reactions/Hit`来自独立作者资源，不能归为原包动画。英雄仅列实际支持的动作。特效与组合列全实际可复用项；库样例若收录须标“未接入”。

角色的每个clip目录项带`usage:"game"|"source"`：前者由导出器对照正式角色消费者登记，后者仅存在于共享素材库。默认只显示game，显式开启“包含未接入动作”后显示source；动作选择、动画墙、搜索和计数使用同一口径。所有动作在普通列表中播放，不添加眩晕／受击专属路径。特效／组合不受此角色筛选影响。

试斩组合读取正式训练场目标配置，默认仅一个面对英雄的假人，result.targets读取实际数量。多目标仅是测试夹具。当前命中播放共享的新作Hit，时长读取Animation资源，网页直接采样正式对象；不额外拼装project_hurt或延长片段。

## clip JSON

```json
{"id":"Idle","duration":1.8333,"fps":60,"loop":true,"bounds":[-70,-90,70,15],"events":[],"frames":[{"draws":[]}]}
```

`bounds`为本段全部采样帧绘制包围框`[minX,minY,maxX,maxY]`，坐标来自实际对象且整段共享；不得逐帧独立居中。`frames`按原生时间顺序固定采样，非循环可含末帧。网页时间定位`floor(t*fps)`并夹取，循环按原duration回绕。事件是`{time,name}`，仅表示已导出的实际事件，不用事件在浏览器重做伤害。

绘制指令已按实际显示顺序排列。`transform:[a,b,c,d,tx,ty]`同Canvas2D setTransform，颜色`[r,g,b,a]`是0～1，已累计祖先modulate，`texture`引用manifest键。命名可额外带`node`用于部件信息。

### Sprite2D

```json
{"type":"sprite","texture":"tex0","transform":[1,0,0,1,0,-30],"sourceRect":[0,0,67,52],"destRect":[-33.5,-26,67,52],"color":[1,1,1,1],"flipH":false,"flipV":false,"node":"Visual/Body/Head"}
```

AtlasTexture可导出实际裁区为独立PNG。hframes/vframes当前帧记录在sourceRect。destRect保留centered/offset，不根据alpha再裁。祖先scale/rotation已经包含在transform。

### Polygon2D与实际网格特效

```json
{"type":"polygon","transform":[1,0,0,1,0,0],"vertices":[0,0,10,0,10,10],"color":[1,1,1,1]}
```

```json
{"type":"mesh","texture":"tex0","transform":[1,0,0,1,0,0],"vertices":[0,0,10,0,10,10],"uvs":[0,0,1,0,1,1],"indices":[0,1,2],"colors":[1,1,1,1,1,1,1,0.5,1,1,1,0],"color":[1,1,1,1]}
```

网格取实际ArrayMesh三角面、UV和顶点色；前后刀光使用真实节点层次。不得用另画的一根圆弧冒充正式刀光。无法导出的消费者必须明确warnings，不伪造素材或暗改源场景。

## 网页验收

一页提供全部角色总览、所选角色全部动画墙、全部特效及实际技能组合；可同屏多角色同步播放、搜索、选择动作、暂停、速度、时间轴、上一／下一采样帧、镜像、缩放、背景切换。组合必须同时显示角色动作、刀光和受击反馈。数据刷新不需启动Godot编辑器；源变化可检测并重建。所有界面中文，原动作名作为追溯信息保留。预览源代码、正式资源与派生缓存分开维护。
