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

### 同步动作原帧

`references` 中只有 `synchronized: true` 的项目启用共享时间轴原帧播放器。字段为 `objectId, clipId, fps, durationTicks, frames`，每段曝光为 `{tick, holdTicks, sprite, label, url}`；重复姿势可引用同一PNG。播放器按源tick选择原帧，不按候选时长百分比重采样，末帧保持，支持反向seek与统一镜像。原图须在导出前按源根锚点对齐同一画布。未标记同步的已有参考继续使用原图链接展示。

EX射击保留20张独立源图、35段曝光、130tick；候选骨骼是60Hz的131个采样，二者分别标注。源人物参考不含枪口特效，候选的独立闪光层由同一开火时刻和真实枪管前口驱动。

## clip JSON

```json
{"id":"Idle","duration":1.8333,"fps":60,"loop":true,"bounds":[-70,-90,70,15],"events":[],"frames":[{"draws":[]}]}
```

`bounds`为本段全部采样帧绘制包围框`[minX,minY,maxX,maxY]`，坐标来自实际对象且整段共享；不得逐帧独立居中。`frames`按原生时间顺序固定采样，非循环可含末帧。网页时间定位`floor(t*fps)`并夹取，循环按原duration回绕。事件是`{time,name}`，仅表示已导出的实际事件，不用事件在浏览器重做伤害。

### 攻击方向预览

四个正式兵种的 `Attack` / `Jump Attack` 可带 `attackDirections: {mode:"horizontal", source:"LegionSoldier.step_visual", facings:{right:1,up_right:1,up:0,up_left:-1,left:-1,down_left:-1,down:0,down_right:1}}`。导出器以八个真实目标方位、分别从原左/右面向调用正式 `step_visual(0)` 核对所得；`1/-1` 为左右面向，`0` 为纯上下目标保留此前面向。

`horizontal` 模式的“攻击方向”用于检查目标方位；该模式仍只回放原左右镜像，方向反射围绕角色原点，镜头使用左右包围框并集；原“镜像”开关继续独立作用于整幅预览。原动作与无方向数据的片段保持原呈现。不得旋转整个角色或另造网页动作曲线冒充上下戳刺；露比动作保持暂停。隐藏武器默认关闭，进入页面即显示现成武器。

已接入共用武器定向的攻击提供实际采样：`attackDirections.mode = "sampled"`，`source = "LegionSoldier.apply_attack_direction"`，`variants` 含同名八方向，每项 `{frames,bounds}`；帧数、顺序和时钟与原动作一致，`attackDirections.bounds` 是原动作及八方向的整段并集。网页直接播放选中方向的实际节点采样，不能再叠加左右反射；全局镜像继续独立作用。原动作保留 `clip.frames/bounds` 供对照，旧版 `horizontal` 数据仍可读取，但不冒充真正的上下攻击。变体与原动作的纹理/网格均校验并预载，缺方向或帧数不符明确报错。

定向在显式绑定的实际武器根上启用。原Animation的实际接触/发射相位决定轴校准，原位置与转角曲线共同绕原握点旋转到目标，保留动作推进与回收；身体、装备尺寸、贴图、手部节点与既有伤害规则不改变。正式士兵与导出器复用同一方法，求值原动画前撤销前次定向，结束/取消恢复。八方向是工作台的取样点，实际方法接受任意平面方向。

正式绑定保存在 `spear_soldier.tscn` 继承场景，不能写回可重导的 `character_5.tscn`。纵向架枪高度由 `directional_attack_vertical_offset` 配置在稳定的 `Visual` 坐标中，按该坐标下归一化方向的 `y²` 连续混合：水平为零、纯上下相同、斜向渐变。偏移先转换到世界，再逆变换到武器父节点，避免原HandRight准备动作的旋转造成横向漂移。该配置改变纵向持枪位置，不改变原动画曲线、贴图或枪长；原动作对照不应用此补偿。

以上长枪接线已推广为共用 `WeaponDirection2D`。组件只接受实际 `Node2D` 武器根、稳定角色坐标、握点及动作功能轴，不识别角色身份、兵种或动作名；消费者在原动作求值前restore、求值后apply。恢复缓存的position/rotation/scale/skew分量，避免Bone2D反复矩阵分解造成比例累积漂移。剑/枪/斧绑定各自整件，弓绑定含弓弦和箭的Bow根；换皮假人与村民/哨兵复用相同能力，方向导出不再限定有stats的兵种。原素材事件决定哪些攻击可注册，弓按实际Arrow功能轴校准，优先OnProjectileRelease；普通Attack没有该事件，其正式结算使用OnAttackHit，因此用这一真实源事件校准，不编造时刻。`directional_attack_axis`是可选挂点，单件武器默认自身+X，组合武器显式绑定实际功能轴，不能把根节点+X当作所有装备的发射方向。

`directional_attack_grip`是装备贴图局部的真实持握点，不能默认把每张贴图中心当作手柄。原单手剑120×61画布的柄在约(26,30)，因此作者绑定为(-34,-0.5)；同画布注册的假人木剑继承该值并传给同一组件。起手原姿态与绑定姿态相同且没有高度补偿时，转向应保持这个柄点的世界位置；后续原握点轨迹继续绕静止握点转向，不是每帧锁死。原动作对照不改。此配置可给换皮角色共用；它仅修正持握，不证明挥砍/刺击/射击等不同动作类型的所有方向都已达到自然表现。

大剑sweep、露比attack_old/attack_new、ex_shot/rifle_shot也以同一sampled合同导出。它们在真实Sword持械骨上转整个武器子树，不拆转机械零件。英雄消费者的`follow_native_grip`默认true，转轴为当前原生pose乘局部握点，保留持械骨随躯干移动的位置；不再把这条握点轨迹绕初始rest点公转。普通兵默认false，仍将原刺出／挥砍位移围绕已核实的rest握点定向。射击按各枪态首发的真实Barrel轴校准；刀光采样和枪口闪光在定向后读取实际世界挂点。ZERO为原动作对照，不施加附加方向。旋风斩是全周攻击、Petal Burst有自身回旋位移，保持原轨迹，不强制锁定单一枪轴。待机提示明确方向只作用于攻击；普通姿态保持原样，缺失方向采样的攻击明确提示更新，不能冒充已生效。

绘制指令已按实际显示顺序排列。`transform:[a,b,c,d,tx,ty]`同Canvas2D setTransform，颜色`[r,g,b,a]`是0～1，已累计祖先modulate，`texture`引用manifest键。命名可额外带`node`用于部件信息。

支持试穿的角色附带 `outfit: [{id,label,sourceLabel}]`。逐帧绘制项以 `outfitSlot` 标记参与换装的层；其中 `outfitOld:true` 使用盾剑卫队原装备，其余为角色当前装备。旧装备由 Godot 按目标关节变换导出，保留原装备的贴图、裁区、局部绘制矩形和槽位层序。未选中的装备不会绘制。两种状态共用同一时间轴和构图，独立特效与技能组合使用正式装备。

### 连续360°方向

右上角绝对定位圆盘保存浮点角度，右0°、下90°、左180°、上270°，不吸附八向。拖动不重置共享时钟；原动作仍读取原`clip.frames/bounds`。缺少连续模型的攻击明确提示刷新，不以最近八向替代。

`sampled`合同保留，并新增`attackDirections.continuous`：`{version:1,basis:"cos-sin-sin2",mirrorWithTarget,facingThreshold,bounds,frames}`。每帧包含`overrides:[{draw,transform?,vertices?}]`，索引指向right变体对应绘制项。每个数值数组由四组系数组成，按`A+B*cos(theta)+C*sin(theta)+D*sin(theta)^2`求值；系数来自同一次实际节点捕获的未量化变换／顶点，不改变原帧和八向原有五位小数输出。只有当前播放帧实时求值，不另写动作时间轴。

源RIGHT/UP/DOWN/UP_RIGHT用于求系数，正常导出逐帧校验全部八个真实源方向，另有非45°角与刀光切层边界的实际消费者回归测试；误差阈值为0.003世界像素。模型要求稳定坐标和持械父基正交且等比，允许镜像，每个采样相位核验；运行时定向本身仍支持非等比父变换，当前网页解析模型不支持时明确失败，不伪造近似成功。

等比检查只是必要条件：当前有纵向补偿的Visual轴与世界轴对齐；若后续旋转稳定坐标并启用补偿，可能产生当前基函数未覆盖的交叉项。必须通过全部源向自检及非45°实际求值回归，失败时扩展模型或明确不支持，不能仅凭等比检查认定兼容。

`mirrorWithTarget`为true时，左右面向按照正式消费者阈值和此前面向保持，在左向使用`PI-theta`求值并反射整幅绘制。士兵／假人阈值0.13，大剑横扫按实际120距离目标和1像素判定换算为1/120；露比源姿态不随目标翻身。独立“镜像”仍作用于最终整幅图。`continuous.bounds`为整个圆周的固定构图包络，不覆盖原动作或八向包围框；旧／新版比较使用并集。

动态刀光每帧可含`dynamicMeshes:[{remove,cutoff,rear:{insert,template},front:{insert,template},segments}]`：移除right基准的旧刀光项；每段`{vertices,uvs,colors,indices}`保持真实源四顶点、曝光UV、顶点色与三角形。顶点使用同一四系数模型，按实际源新端两点平均y与`GreatswordTrail.SPLIT_DEPTH`比较，将完整四边形插回真实前／后层序。导出验证此版本要求的Trail坐标恒等，不将随角度变化的网格当固定拓扑。前端动态顶点绕过旧几何缓存，其他静态资源继续复用。

握点来自实际装备原图及层级：短剑(-34,-0.5)、弓(-2,10.5)，斧／枪／大剑／露比已核对现有根位于实际握持处，保持原配置。弓点位于青色握把而非透明画布中心。这些是装备配置，身体、源动画与贴图不改；连续转向不等于为所有方向重做身体姿态。

普通兵当前纵向持械配置（Visual单位）分别为剑(0,-37.9)、枪(0,-33.15)、斧(0,-33.56)、弓(0,-50.93)，统一按稳定角色方向y²连续混合；同画布换皮继承相应作者场景。TrainingDummy读取同名配置，不能只继承属性却遗漏应用。数值依据既有原图及接触相位的上下伸出差距设置，不因角色名字分支，不全装备套用长枪值。辅助测试使用源alpha包围矩形的变换范围，并跳过层级alpha为零的绘制；这仍非逐像素轮廓验收，须结合实际播放。

`HandRight`在原普通Attack中始终为(0,0)，源剑柄静止坐标约(-28.612,-11.883)，两者并不重合；Jump Attack还存在独立父级抬手位移。不能从节点名称推定手掌锚点，直接转HandRight或绕其零点转武器都会引入柄心公转。已有真实持械骨时优先读取当前骨骼握点；缺少语义挂点的装备才补充局部握点配置，按兼容画布共用。

圆盘是整段动作的展示方向参数：拖动时按当前角度重投该相位及其源刀光历史，不模拟战斗中持续追瞄目标时已留在世界中的旧轨迹。正式`GreatswordTrail.advance`仍保存世界历史；方向预览不能替代这种动态追瞄验收。

### 定向锚点调试

`clip.directionDebug`为可选只读元数据，独立于原`frames/draws/bounds`：`{version:1,binding,frames,continuous?}`。`binding`记录`weapon,parent,frame`相对路径、`mode:"rest_grip"|"native_grip"`、`localGrip:[x,y]`与`verticalOffset:[x,y]`。后两者分别使用绑定根局部和稳定frame局部坐标，不能与屏幕像素混用。

源`frames`与原clip帧一一对应。每帧六点均转换到与绘制相同的reference局部坐标：`parent`为持械父原点，`pivot`为本次旋转中心（持械补偿前），`mountedPivot`为该中心经过最终附加变换后的实际位置，`nativeGrip`为原动画姿态握点，`grip`为最终握点，`weaponOrigin`为实际绑定根原点。点均来自`WeaponDirection2D.debug_snapshot(reference)`读取真实节点及原生缓存，快照不seek、不restore、不写节点。共点是有效结果，不能为了显示分开而改坐标。

支持连续方向的攻击另含`continuous:{version:1,basis:"cos-sin-sin2",mirrorWithTarget,facingThreshold,frames}`，每帧每点为四组二维系数，使用与角色相同的角度、面向保持阈值和镜像约定。正常导出逐帧对照八向实际锚点，容差沿用0.003；未采样对象不补造数据。普通原动作可有源锚点而没有continuous。

前端开关默认关闭，仅对当前可见卡片的当前帧求值；开启后叠加同相机调试层，保留原角色／特效绘制与时间轴。全局镜像只改变显示，不改变详情中的逻辑坐标；显示目标方向时不得将它标成真实武器功能轴。隐藏武器不隐藏锚点，无数据或旧版数据时明确提示并继续播放原动作。调试点不参与相机包围框。

### Sprite2D 绘制指令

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

同一片段内重复的网格几何按完整数值无损合并到顶层 `meshGeometries` 表，绘制项通过 `geometryId` 引用：

```json
{"meshGeometries":{"g0":{"vertices":[0,0,10,0,10,10],"uvs":[0,0,1,0,1,1],"indices":[0,1,2],"colors":[]}},"frames":[{"draws":[{"type":"mesh","geometryId":"g0","texture":"tex0","transform":[1,0,0,1,0,0],"color":[1,1,1,1]}]}]}
```

ID 只在当前 clip 内有效。仅 `vertices/uvs/indices/colors` 进入共享表，贴图、变换、颜色、层级、节点与装备显隐标记仍逐帧保留；形变后的不同几何各自登记。加载后网页共享几何数组和 GPU 缓存，不复制每帧相同的顶点；缺少引用时报错。旧式内联几何继续可读，协议版本仍为 1。此优化不删采样帧、不降低顶点精度、不改变动作和绘制顺序。

## 网页验收

正常刷新为无窗口角色采样加已验证GPU样本复用。manifest可带 `gpuEffectsProvenance`：历史全来源指纹及文件哈希、当前GPU依赖闭包、GPU片段目录摘要与样本文件哈希。服务逐项验证后复制原样本字节并更新新代URL；历史来源证明或文件不符则不发布，不运行窗口化GPU回退。当前依赖与已证明历史来源不同时，可发布新的角色数据及明确标记的历史GPU样本；历史证明、依赖摘要、目录和像素均继续原样校验，不重贴当前来源。老缓存首次迁移须有能还原历史全指纹的审计记录；成功后来源记录随新代传递，后续无需该临时输入。

同一角色的 `attack_old` 与 `attack_new` 各自保存正式动画求值结果，二者的 `bounds` 取整段并集，用于同镜头与同尺度比较，不改其绘制数据。新版下方原参考为8张完整PNG及各100ms的曝光信息；骨骼动作仍按60Hz采样，二者帧数不得混称。

一页提供全部角色总览、所选角色全部动画墙、全部特效及实际技能组合；可同屏多角色同步播放、搜索、选择动作、暂停、速度、时间轴、上一／下一采样帧、镜像、缩放、背景切换。组合必须同时显示角色动作、刀光和受击反馈。数据刷新不需启动Godot编辑器；源变化可检测并重建。所有界面中文，原动作名作为追溯信息保留。预览源代码、正式资源与派生缓存分开维护。


### 分产物更新状态

`manifest.gpuEffectsStatus` 与 `/api/status.gpuEffectsStatus` 使用 `{state:"current"|"historical",pendingEffects:[id],changedDependencies:[path],sourceGeneratedAt,sourceFingerprint,message}`；status另有 `pendingGpuEffects`。`stale` 仍表示角色采样是否对应当前作者源码，不代表旧GPU样本已经重新采样。历史状态下5项卡片及来源显示旧样本标签，顶部持续提示角色已更新／特效待采样；重载页面和下一次构建仍保留这一状态。未改变的当前依赖可正常复用；伪造证明、损坏目录/像素一律失败。`buildMode` 描述无窗口构建路径，新鲜度以每类产物状态裁决。
