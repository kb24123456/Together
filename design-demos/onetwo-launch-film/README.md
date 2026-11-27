# 一二 · 25 秒宣传片

主片：`output/onetwo-25s.mp4`。1920×1080 / 60fps / H.264 / AAC 立体声，25 秒。
静音版本：`output/onetwo-25s-silent.mp4`。文案已在画面内，静音可理解。
可编辑预览：`index.html`，可以播放、暂停、拖动时间轴和开启音乐；导出自动隐藏控制器。
分镜与素材说明：`STORYBOARD.md`、`assets/manifest.json`。

## 画面与事实范围

采用 App 当前发布名「一二 / OneTwo」、仓库内的 App 图标和已有真机演示 PNG，展示待办、子任务、定期任务。
真机截图来源：`/Users/papertiger/Desktop/一二-AppStore-宣传图/editor/public/screenshots/yier/`。素材复制到本工程并记录来源、SHA-256；放大局部有明确裁切记录。
图片为 2026-09-18 的既有演示素材，不宣称是最新 build 61 的实时录屏。页面切换、手机模型、文字和完成笔画属于宣传镜头编排，不能作为 App 实时交互验收证据。未展示 OCR、同步恢复、Widget 或未发布的功能。
没有“已上线”“立即下载”文案或未经验证的排名、评价、用户量。

## 重建

```sh
npm ci
python3 soundtrack.py  # Python 需要 numpy；已有 assets/soundtrack.wav 时可跳过
npm run check
npm run render
npm run verify:playback
```

默认使用 `/Applications/Google Chrome.app/Contents/MacOS/Google Chrome`；可通过 `FILM_CHROME` 指定 Chromium 路径。
渲染由三个独立页面按固定时间采样，默认 1500 个真实时间采样帧，没有补帧或复制帧来充当 60fps。
`FILM_WORKERS=1` 可降低渲染资源占用；`FILM_FFMPEG` / `FILM_FFPROBE` 可替换媒体工具路径。
中间文件在被忽略的 `work/`，依赖在被忽略的 `node_modules/`。

## 声音

`soundtrack.py` 合成原创 96 BPM 底乐与点击、转场、完成和落版音效，固定随机种子。
没有外部曲目、样本或人声；最终 MP4 通过 FFmpeg 归一化到目标 -17 LUFS / -1.5 dBTP，AAC 192kbps。
音频测量不能替代用户试听对音乐风格的判断。

## 验证

- `npm run check`：11 张图片加载、16 个关键时间点、反向 seek 的确定性、缩放预览和浏览器异常。
- `npm run render`：媒体规格、1500 帧、25 秒、音轨、完整解码、黑帧检测，并从成片重新抽取 6 帧。
- `npm run verify:playback`：Chrome 实际播放 MP4 至 25 秒结束，记录最终文件 SHA-256；静音运行以验证媒体播放，音乐风格仍由用户试听判断。
- `output/qa-browser.json`、`output/qa-media.json`、`output/qa-decode.txt` 保存结果。
- 修改 App 源码、构建 App、启动 Simulator、安装真机和外部发布均不属于本工程制作步骤。

网页动效由确定性 `render(t)` 控制；所有依赖和素材本地化，预览不依赖远程 CDN。
