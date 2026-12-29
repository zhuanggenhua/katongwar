---
name: character-ui-handoff
description: 晴钟河谷角色、职业、技能与部队界面的失败复盘与重做入口。
metadata:
  type: doc
  status: 历史归档
---

# 晴钟河谷角色与队伍界面重做交接

**本次上传仅保存旧原型。界面和职业方案均未通过。** 用户已停止本轮设计。新会话先看完整设计稿，得到用户认可后再改正式游戏。不要从旧图继续加控件、换配色或改字号。

## 换电脑先看这里

从 [katongwar 仓库](https://github.com/zhuanggenhua/katongwar) 的 `main` 获取完整工程，解压后双击 `references/ui-research/index.html`。GitHub 文件页会显示源码。在本地保留整个目录，离线即可浏览。只有打开外部出处才需要联网。旧原型对应提交 `657d9cc`，网页里的步骤和数值只供复盘。

| 查什么 | 工程内位置 |
| --- | --- |
| 统一入口、25 个原网页与逐图出处 | [资料馆](../../../../references/ui-research/index.html) · [离线说明与逐页目录](../../../../references/ui-research/README.md) · [按文件查出处](../../../../references/ui-research/sources.json) |
| 从大地图到角色、装备、任务和军队 | [界面图谱](../../../../references/ui-research/界面全流程/界面图谱.html) · [图谱清单](../../../../references/ui-research/界面全流程/catalog.json) · [队伍参考室](../../../../references/ui-research/队伍研究/队伍参考室.html) |
| 对照退回的首屏和旧操作 | [14 张角色实机](../../../../references/ui-research/index.html#profile) · [技能首屏](../../../../references/ui-research/角色实机/profile-jobs.png) · [装备与职业下拉框](../../../../references/ui-research/角色实机/profile-before.png) · [晴钟实机图集](../../../../references/ui-research/晴钟界面/实机图集.html) |
| 追溯未通过的试做 | [旧成长设计](../../../../references/ui-research/晴钟角色与部队设计.html) · [菜单网页稿](../../../../references/ui-research/晴钟菜单设计/晴钟菜单.html) · [军团编成](../../../../references/ui-research/皇家骑士团研究/军团编成对照.html) · [素材盘点与九切](../../../../references/ui-research/界面素材盘点/盘点报告.md) |

### 先核对这几张原图

| 对应问题 | 本地全图 | 原始来源 |
| --- | --- | --- |
| 技能树的图标、路径和学习条件 | [无职转生](../../../../references/ui-research/职业补图/skilltree.jpg) | [GameLine 技能树攻略](https://gameline.jp/mushokutensei-qom/kouryaku/skilltree/) |
| 同职专精怎样区分 | [战争传说](../../../../references/ui-research/界面全流程/原图/25.webp) | [Pro Game Guides](https://progameguides.com/wartales/wartales-tips-and-tricks-for-beginners/) |
| 查看职业和取得资格怎样分开 | [风花雪月](../../../../references/ui-research/界面全流程/fire/exam.jpg) | [SAMURAI GAMERS 资格考试](https://samurai-gamers.com/fire-emblem-three-houses/information-on-certification-exams/) |
| 角色特长及特殊转训资格 | [骑砍Ⅱ角色页](../../../../references/ui-research/界面全流程/banner/image010.jpg) · [老兵的敬意](../../../../references/ui-research/职业补图/veterans.png) | [游民星空](https://www.gamersky.com/handbook/202004/1278808_2.shtml) · [Steam 社区实测](https://steamcommunity.com/sharedfiles/filedetails/?id=2074318401) |
| 异世界成长与成员换装 | [素晴](../../../../references/ui-research/界面全流程/原图/5.png) · [二之国Ⅱ](../../../../references/ui-research/职业补图/equipment.png) | [Entergram 系统介绍](https://www.entergram.co.jp/konosuba/system/) · [Level-5 官方手册](https://ssl.level5.co.jp/game/ninokuni2/pc/manual/ja/menu02.html) |
| 多队比较、阵位、兵种详情 | [部落与弯刀](../../../../references/ui-research/界面全流程/原图/2.webp) · [圣兽之王](../../../../references/ui-research/阵台新版研究/用户原图.jpg) · [皇家骑士团](../../../../references/ui-research/皇家骑士团研究/unit_image01.jpg) | [TapTap](https://www.taptap.cn/moment/470203627999333988) · [Gameannaijo 对照原文](https://gameannaijo.com/unicorn_unit/) · [Square Enix 官方](https://www.jp.square-enix.com/tor/battledesign/) |

图谱收录 23 款游戏的 127 张图和 56 张项目实机。外部图中有 125 张记录了来源页。[奇迹时代 4](../../../../references/ui-research/界面全流程/原图/82.jpg)与[远行星号](../../../../references/ui-research/界面全流程/原图/83.png)仍缺可核实的原网页。队伍参考室另有 132 条记录，两库有重合。旧草稿、用户来图及其他待考图片见资料馆说明。静态截图只说明可见元素，前置、费用、保留和失效条件另查对应版本的规则。

## 为什么失败

上版从程序里有哪些字段开始排版，再拿相近的截图解释。验收查了按钮、扣点、命中、伤势和付费，却漏掉了玩家首先面对的两个问题。玩家能靠图标读出路线吗？查看时会意外改变角色吗？

| 玩家想做的事 | 旧版实际做法 | 造成的问题 |
| --- | --- | --- |
| 快速辨认能学什么 | 把职业切换、天赋、战斗数值、经验和技能解释同时铺开。技能图标很小，根节点常驻名称和解释，底部再抄一次 | 需要逐框读字才能分清路径，图标只剩装饰作用 |
| 比较职业 | 技能页并列三张职业卡，单击就改职业和属性 | 只想查看也会改档。入职资格、办理地点、代价和原技能去留没有对应的流程依据 |
| 培养两个同职人物 | 全职业共用「援护、还击」，换职只换一招和属性 | 斥候、护卫乃至以后的施法者都绕不开盾战。同职差异也只剩同一对选项 |
| 给已有部队找教官 | 重盾教习挂在援护下，突击教习挂在还击下 | 训练士兵先要锁死英雄个人打法。没有查到能证明这个前置的依据 |
| 管理数十队 | 早期只按三队摆展示画面，一度需要逐队查看，后来又把可选操作和调试信息堆回总览 | 小队样图掩盖了大规模查找、比较和连续操作的成本 |

此前引用的参考各自只能回答局部问题。「升级给点」不能证明随时换职，「英雄解锁转训」也不能证明教习必须绑在某一招下。上版的具体连线、技能点、三级上限、10 金价格都只是试验值。

## 继续保留的方向

- 保留项目已定画风、LayerLab 2D 分件和真实 3D 场景。外部参考负责同阶段的操作与信息层级，不移植其他游戏的皮肤。
- 主角与同伴有个人档案，普通兵按兵种、人数和伤势管理。起源与来历容纳召唤、穿越、异界旅客。勇者是极少见的剧情身份，无须独立常驻系统。
- 同职业可以走出不同打法。某些英雄技能可以解锁特殊训练。已有兵源、扣费、保留伤势的能力可复用，具体解锁与成长规则要重审。
- 队伍沿用用户认可的紧凑滚动方向，能同时比较十几队。三队增至四队时保持相同的操作逻辑。角色详情、换装和背包保持连续，换人或返回保留上下文。
- 巨蛙独立在地图活动，路过可战，凭掉落物交公会。接单不强制出发。重做菜单不要顺带改变行军、战斗、掉落或公会往返。

## 新会话先交付什么

1. **按职责核对原图和操作。** 分开查职业取得与变更、学技、同职分流、教官资格和实际转训。异世界题材优先查《素晴》《无职转生》，再查《战争传说》《骑砍Ⅱ》《部落与弯刀》《英雄无敌Ⅲ》等。核实具体版本、画面和操作后果。不要拿其他阶段的菜单或上版试做图作依据。
2. **先定玩法。** 用两名同职业角色各走一条具体路线，再对照另一职业。交代取得资格、学习资源、互斥、转职保留、教习资格和失去教官后的处理。浏览职业不得自动转职。不要先假定等级、转职地点或通用技能树。
3. **放在同一网页评审。** 展示大地图入口、队伍、角色与装备、行囊、技能、职业办理和部队训练如何进入、切换、取消、退出。无需为每件事单开一页。原图、理由和数值表放在游戏画面以外。技能总览让图标、关联和状态承担识别，聚焦时才解释这一项的效果、条件和代价。不要用删掉必要信息来减字。
4. **先自己模拟操作。** 同一画幅对照原图，记录多出的点击、悬停和常驻文字。盖住说明能否区分分支、已学、可学、锁定？只看职业再退出，人物数据是否不变？换人能否原位比较？三队、四队和 42 队能否连续查找、训练、取消和返回？每个多出的元素和步骤都要有具体依据。用户看过并认可设计稿后再接入。

## 复现与代码入口

Godot 4.7.2 正式工程运行 [RunAtlas.cmd](../../../../RunAtlas.cmd)，按 C，点领队头像，打开「技能」。一级点「还击」先不要学，即可复现用户退回的首屏。换到罗恩，再切换职业，检查技能树是否变化。调试版 F7 看 42 队排练，Shift + F7 看三队。排练和旅程隔离。

| 范围 | 代码 |
| --- | --- |
| 页面与输入 | [名册](../../../../scripts/atlas/guild_dossier.gd)、[技能页](../../../../scripts/atlas/guild_lessons.gd) 的 `LEAVES`、`act`、`_skill`、`_details` |
| 职业与前置 | [配置](../../../../data/adventurers.tres)、[人物](../../../../scripts/atlas/adventurer.gd) 的 `change_job`、`skill_restriction`、`can_train` |
| 名册与部队 | [名册](../../../../scripts/atlas/journey_roster.gd)、[装备](../../../../scripts/atlas/journey_gear.gd)、[训练扣费](../../../../scripts/atlas/journey.gd)、[队伍操作](../../../../scripts/atlas/army_roll.gd)、[三维阵台](../../../../scripts/atlas/parade_stage.gd) |
| 实战与结算 | [战斗](../../../../scripts/atlas/hunt_battle.gd)、[战报](../../../../scripts/atlas/hunt_contract.gd)、[流程检查](../../../../tests/atlas_hunt_flow.gd) |

旧版只有四种实装职业技、两条通用分支和一群巨蛙。清场后没有下一场正式遭遇，撤退后训练再战可检查兵种和伤势。未接跨进程存档。旧测试中的一键转职、互斥和价格记录的是旧行为。重做时随获批规则调整，保留防重复结算、装备归属、伤势守恒和演练隔离检查。
