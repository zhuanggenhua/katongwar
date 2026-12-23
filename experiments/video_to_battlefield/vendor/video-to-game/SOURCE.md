# 上游来源

- 仓库：https://github.com/lovisdotio/video-to-game
- 固定提交：`d1a24fd8a47576ec4b3c36388b30deda0631def9`
- 许可：MIT，见同目录 `LICENSE`。
- `study_video.py`、`side_by_side.py` 来自上游 `skills/video-to-game/scripts/`，保留原文；第三方源码按只读对待。
- 本项目只复用离线视频分析、画面对照工具；不接入上游 fal 付费接口、Three.js 游戏模板或 3D 资产流程。
- 依赖：Python 3.9+、PATH 中的 ffmpeg 和 ffprobe。

上游抽样帧以约 0.25 秒间隔编号，并缩至 960 像素宽；不是原分辨率逐帧导出，也不能据无剪切检测结果证明地形固定。需要精确帧位时另从原始 MP4 导出。
