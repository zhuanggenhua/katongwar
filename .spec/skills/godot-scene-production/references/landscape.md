# 林地、岩石与道路净空

[规划器](../scripts/landscape.py) 在外部生成 build_scene.gd 接受的 JSON。先根据单位编队、建筑交互与相机运动确定可用空间，再放大型树冠、成组灌木、散石与草。固定同一套资产和随机种子，每轮只调整一个变量。实测覆盖半径要考虑冠幅随尺寸变化，脚点合格并不能排除树冠挡住军队。

在本技能目录运行。Python 3.10+，仅标准库。$project 为真实工程目录，$dst 为已有项目外目录，使用新文件名。

~~~powershell
python -B scripts/landscape.py assets/landscape.json --project $project --output "$dst/placement.json"
python -B scripts/test_landscape.py $project
~~~

[样例](../assets/landscape.json) 使用 ForestLegions 的素材。位置相对 parent 的局部 XZ，默认平地 Y=0。与已有 WorldEnvironment、灯光和运行时生成器分开检查，不要把同一套装饰加载两遍。

- bounds 依次是最小 X、最小 Z、最大 X、最大 Z。blocked 是同格式禁放矩形，把已有建筑、集结区、出入口与动态生成器预留位置加入。可从 game-architecture 配置中取 obstacles 与 clearances 的 rect，核对坐标与单位后使用。
- roads 的 path 为 XZ 折线，width 是全宽，按点到线段的最短距离加对象半径避让。此处只留出道路，不绘制地表或生成导航。
- elevations 可填等距二维高度数组，覆盖整个 bounds。列向 +X，行向 +Z。取脚点处双线性插值及梯度斜角，max_slope 单位为度。实际地面由项目提供，台阶、多层桥、悬崖与复杂碰撞需要在引擎中逐点检查。
- groups 按优先级依次落位。height 为整张纹理的高度范围，radius 为固定占地半径，须覆盖允许的最大尺寸。textures 在项目内等概率取样。clusters 每项为中心 X、Z、标准差，82% 的尝试靠近随机选中的中心，其余在全域均匀采样。没有中心时全部均匀采样。
- 输出每个对象单列一层，count=1，采样范围两端相同，以便沿用原生成器的纹理脚点算法。用 placement.json 作为 --config。0 为规划达标，1 为输入或文件错误，2 为放置不足且不写文件。按拒绝原因查地形、禁区与间距。限中小规模离线试排，碰撞查找随已落位数量线性增长。
- 原生场景验收时再核对总量、种类、脚点、阴影、树冠轮廓、重复感和多机位指挥通道。对签名不同的资源或非平地，不套用统一平面落脚报告。

本机原素材路径验证了 14 棵树、8 块岩石与 22 丛灌木的配置。独立测试还覆盖同种子复现、种子变化、道路折点、坡度和禁区拒绝。本记录只证明布局数据，未对新布局重新实机取图。


## 战场林带

先画出部队能集结、通过和转向的连续空地。将编队最外侧两列的中心距加两侧单位半径和余量作为直线净宽，在弯道、桥头、城门和坡道另留阵形扫过的空间。用 blocked 保护展开面，用 roads 保护通道。相邻禁区留缝时按整队宽度实测。水面、高崖和场外远景不能计入机动空间。

看参考时分别标出地形和林地边界、林间开口、两侧进出路线。可对照 Creative Assembly [5.2 地图调整](https://community.creative-assembly.com/total-war/total-war-warhammer/blogs/30) 中 Reikwald Forest 的连续林带、The Olden Pass 的谷口和 Turtle Fields 的路边退让，以及 [5.3 地图调整](https://community.creative-assembly.com/total-war/total-war-warhammer/blogs/34) 中 The Flats of Kislev 的两岸差异。[Terry 地形绘制](https://wiki.totalwar.com/w/TWWAKT_Painting) 可用于理解分区、密度和林间空白。下面的参数和算法为本工具的实现。小地图描出的占比只适合比较同口径样本，不能推导统一覆盖率。

1. 顺山脊、坡肩、河弯画少数几条有连续方向的林带。两岸一侧伸出、另一侧退让，留出观察和绕行的位置。先给每片林子指定作用，再判断是否需要树。砾石、灌丛、远景生成器共用相应禁区。
2. 在现有 group 中合并以下可选字段，保留原有 id、textures、height、count 等。按最大冠幅和道路的实际净宽调整长度单位。

~~~json
{
  "radius": 1.2, "stable_cell": 3.4,
  "belts": [[[-16, 2, 4], [0, 8, 8], [13, 1, 5]], [[12, -17, 4], [9, -9, 3]]],
  "glades": [[0, 6, 3.5]], "feather": 2.5
}
~~~

3. 每条 belts 折线至少两个 [X,Z,半宽]。按最近投影插值半宽，取各段并集，限制树根所在区域。feather 是从边界向内线性增密的宽度，0 关闭。glades 每项是 [X,Z,净半径]，按净半径加对象 radius 排除。仅对该组有效，其他组需复用同一空地。clusters 只改变候选偏好。stable_cell 按世界格固定候选，同种子改单片后核对幸存实例。空间不足时查 belt、glade、road 等拒绝计数，优先调整数量或带宽。
4. 运行时原生生成可复用这些几何约束，以实际冠幅复核，避免叠加离线实例。先用俯视图看林带是否连贯，再看常用指挥镜头、侧向低角度和行军转弯。检查树冠遮兵、石块堵口、贴坡和林间出口。量化时分别注明区域、采样粒度、林区或树冠投影并集。根数、视觉覆盖和实际可通行性分别验收，有导航时再跑整队动态通过测试。

## 建筑整块选址

先由实际地形、冠幅、建筑与道路占地制作可建格网，入口连通和道路朝向单独核验。只在整格都适用时标为可建，不能只看中心高度。按不同高度的行走面分别建图。示例可直接用 `python -B scripts/sites.py assets/site.json` 运行。

- map 为等宽行，沿 +Z 排列，每行沿 +X。点号为可用，# 占用、~ 水、^ 不合格坡地、= 道路均不允许占用。origin 是左上角世界坐标，cell 为方格边长，focus 为期望的世界中心。size 是占地的列数、行数，pad 是四周额外净空格数。米数向上取整到格，旋转建筑先取保守外接框。
- 检查所有能完整放入的矩形，以整块含净空无冲突为前提，按中心到 focus 的直线距离、行、列依次择优。输出中的 origin_cell 从 0 起，footprint 是实心范围，reserved 连净空一起计入。沿用同一坐标系，把 reserved 追加到 landscape 配置的 blocked，将 footprint 用于 game-architecture 的实体占地检查。多个候选建筑要先把已选地块标成占用，再选下一处。
- 退出 0 有候选，1 输入有误，2 无解。无解时不得回退到原点。nearest_rejected 只列最近的一个失败候选及冲突格数，不代表全部冲突。此脚本不会改变工程、自动平整地形或保证实机可达。用 `python -B scripts/test_sites.py` 对照穷举结果。

参考 [FrameRonin 小镇整块选址](https://github.com/systemchester/FrameRonin/blob/4472253dbf848289a3631bef4bf4d101f2929490/frontend/src/components/infiniteMap/infiniteMapCity.ts#L446-L516)。本实现用二维前缀和处理禁区，不依赖其图集或网页。


## 固定地格

多人分别调整院落、道路和林地时，可给需要保持稳定的植被组加 `"stable_cell": 3.6`，单位与世界坐标相同，至少为组半径的两倍。未设置时沿用原算法。以示例的 trees 组测试，一块占用一棵树位置的小禁区只会剔除冲突候选，余下地格保持 ID、位置、贴图、高度、翻转。每组上限 20 万候选，适合离线中小区域。数量不足按原规则报告失败。

地格以世界原点对齐。种子、组名和地格坐标共同决定候选，粗格控制林团，细格控制局部扰动，原簇中心提供额外权重。保留坡度、道路和占地检查。固定数量时补位可能出现在远处，组间互斥仍可能挤掉下层候选。变更种子、格宽、组名、半径或纹理顺序会影响结果。参考 [FrameRonin 的按格散布](https://github.com/systemchester/FrameRonin/blob/4472253dbf848289a3631bef4bf4d101f2929490/frontend/src/components/infiniteMap/InfiniteMapScene.tsx#L790-L827)。
