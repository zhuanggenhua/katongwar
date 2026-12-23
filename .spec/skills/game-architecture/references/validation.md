# 来源与验证

2026-12-15 只读审查 Raea 0.1.17 发行包中的 `skills/raea/3d/rooms.md` 及 `sdk/room/src/room/layout.ts`：其方法强调按实测占地建立空间关系、留空及冲突检查。`sdk/room/package.json` 标识 `@raea/room` 0.1.0，FSL-1.1-ALv2。此技能独立设计并用 Python 标准库实现矩形检查和保守网格搜索，不调用、复制或依赖该 SDK；不继承其室内通道数值，净宽阈值由项目提供。

原平面验证使用 `python -B scripts/test_layout.py` 检查可通、障碍相交、留空侵占、堵路、净宽不足、输入错误和越界。用 `python -B scripts/check_layout.py assets/example.json` 复核二维示例。

剖面验证使用 `python -B scripts/test_section.py`。对照宽门中央柱与侧向通路、触顶和低梁、下降门槛、过窄和过低的开口、不同方向的门洞、连片遮挡、平台摆桌、重复或缺失声明、SVG 切面选择和特殊字符。用 `python -B scripts/check_layout.py assets/section.json` 复核门洞和平台示例。[同源平面与剖面](sections.md) 记录参考版本、出图方法和限制。

测试使用内存和系统临时目录，无需安装建模软件或启动引擎。通过不代表正式场景已经实机核验。
