# 战场生图交接

以下两张图已纳入Git，可在其他电脑拉取后直接读取，不依赖原电脑的Windows绝对路径。

| 输入 | 仓库文件 | 职责 |
|---|---|---|
| 图1 | [legatus_4.png](legatus_4.png) | Legatus战斗地面的斜俯视投影、纵深、地物疏密；不是营地或城镇布局 |
| 图2 | [Tree_03_Green.png](../../assets/world/nature/Tree_03_Green.png) | 本项目LayerLab原厂平涂、颜色和轮廓画风 |
| 攻城图（旧/已废弃） | [siege_ortho_approved_v1.jpg](siege_ortho_approved_v1.jpg) | 2026-12-08 初版方案A空间底稿；已被 2026-12-09/10 用户否决，不再作为场景布局或生图依据 |
| 攻城图（当前基准） | [siege_v3_totalwar_concept.jpg](siege_v3_totalwar_concept.jpg) | 2026-12-10 全战地形重构版攻城关卡蓝图：单面石墙、唯一双开木门、墙顶两列驻兵、Tower_01比例小箭塔、阿尔道夫式非棋盘斜曲街巷与双占点、南皋式城外磨损坡地与林地边界 |

图1来自[Legatus官网](https://legatusgame.com/)轮播的[具体战斗图片](https://assets.zyrosite.com/cdn-cgi/image/format=auto,w=1920,fit=crop/XPPHf9e6XQtTck6A/4-QrDgH42ZsKfzbvxx.png)。2026-12-05通过内置Browser读取并导出已加载图片，原返回AVIF，仅转存PNG，保持1920×1080完整画面；未裁切或重绘。商业游戏图用于研究/生图参照，不作为项目自有素材或游戏运行贴图。

图2来自用户本地已购`2D Minimal World - Forest Village`包的原素材。本次按用户明确要求单独纳入交接，文件仍在正式素材路径，避免另存一份产生差异；不表示其他付费原包及素材被整体上传或更改许可。尺寸与SHA256见[manifest.json](manifest.json)。

当前任务：生成整张拟建战场的地形总图，再依据通过的地形图搭建Godot场景。Legatus原图是战斗近景；向外扩展得到的是本项目候选关卡，不是已核实的Legatus全地图。提示词保持简短，明确两张图各自职责；整体大形、透视偏离时回原参考重生成，不在被否决底稿上持续微调。不自行添加没有依据的城防，不把旧城门图作为布局基准。

`experiments/full3d/`、`experiments/smm_reference/`等历史实验源码已纳入仓库，实验目录未被忽略；3D方向仍已停止，不因保留代码而恢复开发。测试截图、日志和预览导出缓存继续排除。完整Godot运行的其他本地素材按[工程README](../../README.md)还原；仅进行本次生图交接只需以上两张图。
