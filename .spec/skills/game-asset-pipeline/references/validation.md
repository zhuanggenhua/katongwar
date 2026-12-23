# 来源及验证记录

2026-12-15 只读审查 Raea 0.1.17 发行包中的 `skills/raea/3d/assets.md`；其内容强调模型依赖、尺度、原点与片段核查，未见文档内版本号。另查本机 `blender/pack/blender-export-pipelines/SKILL.md`（metadata 1.2.0，声明 Blender 5.3）和 `threejs/pack/threejs-gltf-loading/SKILL.md`（声明 three r187）。本技能仅独立实现通用文件检查，没有复制或依赖上述代码；这些版本不代表用户实际项目版本。

无引擎只读测试：`python scripts/preflight.py $project/assets/full3d/adventurers/Characters/gltf/Barbarian.glb`，报告 glTF 2.0、生成器 Khronos glTF Blender I/O v1.7.33、1 个 GLB BIN、1 张内嵌 bufferView 图片、76 个动作和 1 个皮肤；13 个网格实例 primitive 的静态盒估计尺寸约 2.975 × 2.398 × 1.850。蒙皮和动作未应用，不能解释为角色实机尺寸。文件未改动。

`python scripts/test_preflight.py`：变换和依赖正例、缺图和缺包围盒反例、GLB 内嵌依赖与截断文件、节点循环、网络路径与编码共 5 项通过。此工具未解码几何、纹理或动画，不检查文件全部规范、扩展语义，也没有进行目标引擎导入验证。
