# 全3D试验资产来源

原始第三方资产只读。角色没有使用生成图、整身精灵、代码摆动或重造骨架；场景也没有手画 SVG。`assets/full3d/` 是正式工程内的候选3D资源，配置和适配逻辑由本工程拥有。

| 来源 | 核对版本 | 授权与本地位置 |
|---|---|---|
| [KayKit Adventurers 1.0](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0) | `672074b73ba276876a19e8816ecdc5241817ab47` | 原 LICENSE 为 CC0，保留在 `assets/full3d/adventurers/LICENSE.txt` |
| [KayKit Medieval Hexagon 1.0](https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0) | `84fa4e91af6a88989be7c99e0891cede11f2ca38` | 原 LICENSE 为 CC0，保留在 `assets/full3d/medieval/LICENSE.txt` |

已读取原 `Medieval_Hexagon_UserGuide_v1.pdf` 中的模块建筑、道路与拼装建议；作者指南留在素材根目录。原 grass、road、wall、gate、home、tavern 和 trees 模型由场景作者工具引用；门叶沿作者原轴转动，不新画门或楼梯。平面可自由移动，不把素材的六角形底面解释成六角回合玩法。

## 角色消费结构

原 GLB 内的 Skeleton3D、蒙皮权重、BoneAttachment 和装备网格保持原结构。`Full3dVisual` 实例化原 GLB，仅为播放策略复制被用到的 Animation 资源以设置循环；不修改供应商文件。动画时钟由会战统一推进，攻击接触相位写在 `data/full3d/*.tres`，受击与死亡仍播源动作。角色前方已在原模型核为 +Z。

| 试验编队 | 原模型 / 装备 | 源攻击动作 |
|---|---|---|
| 盾剑卫队 | Knight / 1H_Sword + Round_Shield | 1H_Melee_Attack_Slice_Diagonal |
| 大剑卫队 | Knight / 2H_Sword | 2H_Melee_Attack_Chop |
| 林地弩手 | Rogue_Hooded / 2H_Crossbow | 2H_Ranged_Shoot |
| 战斧突击队 | Barbarian / 2H_Axe | 2H_Melee_Attack_Chop |

这个版本没有原长枪和弓模型，故3D对照显示大剑、弩，不把外观不同的武器假称为原2D长枪与弓；2D配置不改。盾剑、弩和战斧直接引用既有 TroopStats 资源；仅新增大剑拥有独立只读配置。状态由实际单兵持有，共享 CombatDamage 的伤害和盾牌公式。原模型76个动画条目含静态姿势，不能表述成76段完整动作；本入口仅绑定上述攻击以及 Idle / Walking_A / Running_A / Hit_A / Death_A 等实际采用动作。

模型统一缩放0.75，Knight实测身高约1.85世界单位；跑步脚速由原 Running_A 的落脚段测得约4.5原模型单位/秒，播放速度跟随实际移动速度。所有动作质量仍须在实际入口原速查看，资产审核通过不等于整场战斗验收通过。

素材原仓库的只读核验副本位于系统Temp，不是第二份维护工程。持久真相为本工程资产、Resource、作者工具和保存场景。依赖与SHA-256由 `asset_manifest.json` 记录。
