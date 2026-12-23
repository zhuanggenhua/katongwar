# 规则图集和 GIF 的只读复查

适用于保留动作的换皮、选方向图、合成特效或动画交接。已知规则网格才填行列。部件图、骨骼、稀疏图集按原来的 atlas_tools.py、verify_frame_contract.py 和实际消费者核对，不要为了使用本工具烘焙或改格式。逐格原画仍由人检查朝向、握点、运动和事件。自由创作的动作允许改变停顿，不套等帧要求。

在本技能目录用 Python 3.11+ 和 Pillow 运行。以下文件均用真实绝对路径，报告放工程外的新路径。

~~~powershell
python -B scripts/sequence_audit.py "$src" --grid 6 4 --count 22 --out "$baseline"
python -B scripts/sequence_audit.py "$src" --grid 6 4 --count 22 --baseline "$baseline" --candidate "$candidate" --out "$review"
python -B scripts/sequence_audit.py "$gif" --candidate "$newGif"
~~~

- 仅接受每通道最多 8 位的静态 PNG，16 位原图另走保留位深的检查，勿擅自降位。GIF 解码帧不得超出初始画布。PNG 按列数、行数从左到右逐行读取。这里 24 格中的前 22 格是动作，剩下的必须透明。省略 count 表示全部参与。有效范围内的空格会列出，先对照原时间轴确认意图。时长和锚点来自实际引擎清单。GIF 不传网格和帧数，按文件解码的帧与毫秒时长比较，缺失时长记为 null。编码器可能合并停帧。
- 帧号从 **1** 开始。atlas_tools 的默认网格 ID 从 0 开始，交接时换算。重复分组只忽略完全透明处的隐藏 RGB。保留有意停帧，检查原本不同的帧是否合并、原本相同的帧是否拆开。动作有意改变时只做单独盘点。
- 只对需要独立绘制的方向使用下列选帧检查。先看原片，按项目要求列出完整方向集。对照刚才的 source.sha256 和实际帧号写 choices 文件。示例为只有两个独立方向的素材。

~~~json
{"sha256":"换成源文件摘要","picks":{"left":{"frame":2,"reason":"脸和前脚朝左"},"right":{"frame":9,"reason":"脸和前脚朝右"}}}
~~~

~~~powershell
python -B scripts/sequence_audit.py "$src" --grid 6 4 --count 22 --baseline "$baseline" --choices "$choices" --directions left right
~~~

项目通过翻转同一贴图得到方向时，只登记真实独立源帧，另查运行时翻转。选的是源文件；复核候选方向时用候选作新的源。方向集合、理由、帧号、源摘要和可见像素均参与检查。peak_alpha 给出每格最高透明度通道值，几乎不可见的图像也可能非空。看错方向、不同帧互换、可见性过低和近似重复仍需目检。退出 0 表示已请求的结构检查通过，1 表示候选差异待查，2 表示输入、版本、选帧或输出路径有误。脚本仅写明确指定的新 JSON。自检用 `python -B scripts/test_sequence_audit.py`。

方法来源见 [FrameRonin 官网 Skill](https://frameronin.com/codex-skill) v1.14.8 的 reskin 与 turnaround，以及[完全重复帧分组](https://github.com/systemchester/FrameRonin/blob/4472253dbf848289a3631bef4bf4d101f2929490/frontend/src/lib/spriteGridDuplicate.ts#L79-L145)。本地独立实现，无账号与上传步骤。


## 同帧黑白底还原透明度

只有原生透明图无法取得，且同一个渲染源能在纯黑与纯白底各导出一次时才使用。在原尺寸上固定相机、骨骼姿势、帧号、曝光、灯光、随机种子和抗锯齿。背景改变不能影响前景反射或后处理。两张图都须为不透明、同尺寸、相同色彩配置的 8 位 RGB/RGBA PNG。只适用于在存储的颜色数值上按普通透明度合成的图像。两次独立生图、视频压缩帧、色调映射、加法发光和线性混合后再编码不满足这个假设。保留独立发光层。

在技能目录执行 `python -B scripts/dual_matte.py black.png white.png new-alpha.png`，输出使用项目外新路径。逐像素用三通道差值中位数估计透过率，从黑底求前景色，再分别合回黑底和白底，任一通道最大误差超过 2 即拒绝输出。只保留原 ICC 配置，其他附带元数据不保证保留。成功退出 0，输入、回合成或路径错误退出 2。不会覆盖原文件。全空和完全没有底色变化的样本拒绝处理。用 `python -B scripts/test_dual_matte.py` 自测。

两幅输入即使满足公式也可能错帧，尤其是灰阶轮廓和低透明度区域。输出后在明暗底、彩色底和实际显示尺寸上复核边缘、接触点和原时序，不能依赖误差数值独自放行。参考 [FrameRonin 双背景方法](https://github.com/systemchester/FrameRonin/blob/4472253dbf848289a3631bef4bf4d101f2929490/frontend/src/lib/doubleBackgroundMatte.ts#L21-L61)，本地独立实现。
