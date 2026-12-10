# 本地素材核查 · 2026-12-01（已更新新增 Character Maker）

来源目录：`E:\zhanggenhua\temp\换皮测试\卡通角色尝试`。所有原包只读。

| 来源 | 实际内容 | 本原型用途 |
|---|---|---|
| 2D Characters - Minimal Characters.unitypackage | 64 个 PNG、8 个静态 Man 预制体、PSD / PSB；没有 .anim / .controller | character_1 战斧、character_3 剑士、character_5 长枪盾、character_6 弓手 |
| 2D Minimal Characters.zip | PNG 分件与背景，未发现 Godot 工程或动画文件 | 核查，无额外导入 |
| 2D Minimal World - Forest Village.unitypackage | 385 PNG、399 prefab、16 asset、8 anim、2 unity 场景 | 草地 / 水面 / 路 / 桥 / 栅栏图集和部分建筑植被 |
| FREE_SkeletonPack_ByPhewcumber.zip | 17 张骷髅序列图集 | 风格不同，本版未使用 |
| 街机骷髅分件.zip、单张骷髅图 | 现有试作分件 / 静图 | 本版未使用 |

### Forest Village 房屋复原

本地包的 `Demo/ForestVillage.unity` 提供完整村庄示例，`ResourcesData/Prefabs/Preset/` 含带预览图的成套房屋。当前地图使用 `House_Red`、`House_Front_Blue`、`House_Brown_Wood` 和 `House_Green` 四个来源。项目生成器按预制体的子节点位置、贴图导入枢轴、绘制顺序和地面碰撞换算到 Godot，整幢统一缩放。恢复清单记录了实际引用的原素材文件。 [官方演示](https://layerlab.itch.io/2d-minimal-world-forest-village) · [地图生成器](tools/build_battlefield.gd)

渡溪村另使用原包 `Inn`、`Forge`、`Apothecary`、`House_Width_Yellow` 与 `House_Width_DarkGray_Open_3` 五组部件，在 `scenes/village/` 中保留 Godot 子场景。渡溪村的土路和碎石取自原厂图集，顺着实地的门径、院坪、铺地合并；石桥和卸货台使用原厂道路图集中的石桥与木桥切片，木台的地面范围由布局资源记录。风车在 Godot 的 `AnimationPlayer` 内播放连续旋转，参考原包 `Windmill_Wing_Idle` 的 9 秒周期；炊烟使用原包 `Smoke2.png` 与 Godot 粒子节点。恢复清单登记了原 PNG 位置。

渡溪村石城门为项目新制透明贴图 `assets/village/stone_city_gate.png`。内置 ImageGen 使用上一轮渡溪村门内首街实机截图作为画风参考，提示词指定 2D 斜俯视卡通、透明门洞、暖灰石墙、两侧不同轮廓的塔楼和短城墙，局部墙段由 Godot 图集区域重复组装。阿克塞尔城门官方背景用于目视核对门墙与道路的关系。 [城门背景原图](https://pbs.twimg.com/media/EVitL3cUMAYl0hM.jpg?name=orig)

多屏战场的道路纹理由本地素材恢复流程从原道路图集裁出，保存在忽略的 `assets/world/tiles/RoadSurface.png`。正式场景以外部纹理引用使用它。

## 新增素材与当前使用

`2D Minimal - Character Maker 1.1.0.unitypackage`：933 PNG、20 anim、2 prefab、1 controller、29 C#。已使用原 Character/Rider 层级与原动画，选取兼容角色 / 武器部件用于四类兵；具体来源、时长、事件、外观变化与当前未使用动作见 `NATIVE_ANIMATIONS.md`。原包只读，Unity C# 不进入游戏。新增包含坐骑图片，当前战斗尚未配置骑兵。

以下五项为初始批次的核查历史，涉及“没有原动作”等结论仅适用于当时的静态 Minimal Characters 包；目前游戏动作已改用新增 Character Maker。

## 初始批次五项核查（历史记录）

1. **动画格式**：Minimal Characters 为静态 PNG + Unity prefab。没有发现 Godot 原生骨骼、Spine JSON 或人物序列；Forest 的 8 个 Unity 动画涉及喷泉、投石车待机 / 装填 / 攻击、风车、火把，以及场景 demo 角色 Walk / Run，不能据此宣称这 8 套角色已有完整原生动作。
2. **动作清单**：本原型新写 Godot AnimationPlayer 分件变换；原厂人物动作待后续补齐。未将静态图拉伸当作生成视频或原厂动画。
3. **朝向**：本批人物是单个 3/4 侧正面部件组合，采用左右翻转，未发现背面 / 4 / 8 方向人物资产。
4. **换装与破损**：人物头、身体、披风、武器、双腿等独立 PNG 可运行时替换；本批没有可确认的破损状态资源。原型破盾采用隐藏盾 + 橙色裂标记。
5. **场景成本**：已完成一张最小地图的 PNG / atlas 提取及 TileMapLayer 重建。Unity prefab、自动拼接规则和 AnimationClip 不会自动在 Godot 复用；本版未移植全包 399 个 prefab，也未照搬 Unity 场景。现有 Godot 地图是唯一维护来源，可由工程内脚本重建。

## 初版来源与驱动（已由新增原动作替换）

- PNG、Unity prefab 初始位置 / 部件排序：用户本地 Layer Lab 商用素材包。保持原始源包，不修改第三方代码。
- 游戏实际动画：Godot `AnimationPlayer`，新写 idle 1.5s、walk 0.55s、attack 0.72s、hit 0.22s、dead 0.5s；左右翻转，未使用骨骼或蒙皮，也没有导出采样序列图。
- 场景：原始 256px atlas 切片，经 TileMapLayer 缩放构成 64 世界单位网格。地图脚本和 Godot 场景为项目适配代码。
- 中文 UI 字体：本机 `C:\Windows\Fonts\msyh.ttc` 的项目内副本，仅用于本地原型。
- MCP：`@tugcantopaloglu/godot-mcp` 本机包 3.1.0，原始桥接脚本 SHA256 与本机源文件一致，MIT 许可保留在 `addons/godot_mcp/LICENSE`。
