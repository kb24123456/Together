# OneTwo 扁平小球 · Metal 独立试演

用户选中了 C 的纯色方向，喜欢结尾抱星，希望重做流汗、单眨眼、托腮与写字。C2 是基于这份反馈做的试演。这里记录的是接入前的独立试演。现行 App 已采用原生绘制，[正式接入与验证](Production/README.md)单独记录。

用户喜欢 C2 短片和新创作的动作。后续 [C3《小小奇遇》与《镜子慢了半拍》](Theatre/README.md) 提供了八个新动作、双球特别篇与可以摸头和唤醒的 Mac 互动版。C 与 C2 仍可独立查看。

## 从这里看

交付根目录为 `~/.codex/visualizations/2026/12/21/01a29aea-ab3d-7551-9991-42eccc992bf3/`。媒体和试用版放在本机，仓库只留源码。

| 文件 | 看什么 |
| --- | --- |
| `C2/preview/story.mp4` 与 `story-dark.mp4` | 11.8 秒的连续表演《想到了！》。托腮的手接着撑稳身体，停笔后顺势抬手擦汗，向你单眨眼，最后接星。 |
| `C2/preview/OneTwo-C2.html` | 离线打开。C 与 C2 共用同一条视频时间轴，可暂停、慢放、逐帧、分段循环、点小球放大，切换主题、40pt / 30pt 模拟和漫画符号。还可打开短片与导航示意。 |
| `C2/OneTwo Motion.app` | Apple Silicon、macOS 26 以上的本地临时签名试用版。拖动引导视线，点小球庆祝，输入后停 0.9 秒回到持笔，回车抱星，Esc 收笔。支持中途换版本、关点缀、打断和重播。文字只在本地窗口内，减少动态效果时改用静态姿势。 |
| `C2/preview/compare.mp4` | 26 秒带标注的动作对照。5.7 秒开始书写，13 秒擦汗，16.2 秒托腮，19.5 秒单眨眼，23.6 秒抱星。 |
| `C2/preview/header.mp4` | 15.6 秒的浅深色导航示意。上方进度文字只用于演示，未放入 App。 |
| `preview/OneTwo.html`、`OneTwo Studio.app` | 上一轮的 Rive 和 A、B、C 对照及 Mac 试用版。A 有浅渐变，B 和 C 为纯色。C 加强视线先行、歪头与侧面接星。 |

## 表情与动作

从[任天堂与 HAL 研究所的卡比贴图](https://store.line.me/stickershop/product/6286/ja)观察姿势、道具和短动作线，从[《团子大家族》片尾画面](https://static.fandomspot.com/images/07/7677/03-clannad-ending-credits.jpg)观察极少五官与依靠的姿势如何表达情绪。试演只绘制 OneTwo 原有的圆形主体、双眼与圆手。身体不做明暗塑形，不加嘴、细胳膊和投影。

| 时刻 | 身体和视线 | 可关的漫画符号 |
| --- | --- | --- |
| 好奇 | 先看向目标，稍歪头，两眼开合有差异。 | 两根小短线。 |
| 开心 | 轻轻低头，双眼变弯，双手先后贴脸。 | 珊瑚色脸颊。 |
| 托腮 | 右手接住脸，接触处略微凹下，眼睛从左下转到右上，停一下再抬头。 | 两颗思考泡和一点金光。 |
| 写字 | 一只手握笔，另一只手撑稳。视线提前约 73ms 跟随笔尖，落笔略下压，停笔抬眼回看。 | 三次点到即止的笔尖短线，无残留笔迹。 |
| 擦汗 | 愣一下，汗珠往下滑，抬手擦掉，再闭眼松口气。写字转擦汗时沿用撑住身体的手。 | 两滴飞溅。主汗珠和手势保留。 |
| 单眨眼 | 先压低再歪头，单眼收成长而浅的弧线，手抬到脸侧。 | 眼尾带出一大一小两颗星芒。 |
| 抱星 | 沿用 C 的起跳、侧身伸手、落地缓冲、抱紧和笑眼。 | 保留完整原动作，包括接星的星芒。 |

日常使用建议先关点缀，在首页 40pt 和编辑 30pt 下看眼神与轮廓是否清楚，再决定在哪些时刻加入符号。长时间输入适合安静的手笔动作。金色星芒可留给单次回应和庆祝。彩色铅笔、短线和新的眼距属于试演提案，现行设计指南里的书写样式仍有效。

## 技术和接入边界

- [Motion.swift](Motion.swift) 在收到事件时采样当下姿势。C2 常规表情里，身体跟随眼神约 64ms，连续拖动另用带初始速度的曲线追踪。试演的 [Live.swift](Live.swift) 接收本地输入，和 App 的事件控制分开。Mac 窗口用 SwiftUI 管理，MTKView 在本地以最高 30fps 绘制，暂停及减少动态效果时停止自动刷新。没有每帧向 SwiftUI 发布姿势、重排或读回 GPU。
- [Flat.metal](Flat.metal) 与 [Acting.h](Acting.h) 在顶点阶段求动作、触点和道具位置。[Expressions.h](Expressions.h) 在可见半球上反算每只眼睛的局部坐标，转向时远侧眼睛自然收窄，轮廓连续收成眼弧。进出抱星时衔接同一条轮廓，避免打断时突然换脸。
- [Header.swift](Header.swift) 使用模拟输入驱动项目现有的 MascotPlaybackOwnership 和 MascotBehaviorState。检查编辑归属、停输 0.9 秒、开始返回后拒绝旧输入、逾期反馈和庆祝冷却。确认胶囊复用 MascotNoticeGeometry 与 MascotConfirmationMotion。导航视图和时间线为 Mac 离线合成，无任务写入，也没有启动 iOS。
- 当前 AppRootView 没有主动发出单眨眼反馈，也没有在首页构造处理中状态。托腮和单眨眼可在试演里独立触发。演示中庆祝的外观可选，子任务已有的「接住星光」与主任务完成仍然独立。若后续选择接入，需保留现有触发条件、共享导航视图、冷却和静态降级，避免把逾期画成长时间催促。

## 复现

从本目录运行。独立试用版只需 Xcode 和 Metal 工具链。每次用新目录。交付时的图标、带标注的对照视频另行封装，不影响实时绘制和离线网页。

```zsh
out="$(mktemp -d)"
./build-lab.sh "$out"
lib="$out/OneTwo Motion.app/Contents/Resources/flat.metallib"
swiftc -swift-version 6 -O Motion.swift Live.swift Painter.swift Capture.swift Check.swift -o "$out/check"
"$out/check" "$lib" "$out/checks"
```

导出 C2 网页和短片另需 FFmpeg 或 Python 的 imageio_ffmpeg。

```zsh
swiftc -swift-version 6 -O Motion.swift Painter.swift Capture.swift Export.swift -o "$out/export"
"$out/export" "$lib" "$out" 512 1 c
"$out/export" "$lib" "$out" 512 1 c2
for theme in light dark; do
  "$out/export" "$lib" "$out" 512 1 c2 "$theme" plain
  "$out/export" "$lib" "$out" 896 1 c2 "$theme" story
done
swiftc -swift-version 6 -O Motion.swift Painter.swift Capture.swift Header.swift \
  ../../../../Together/Features/BrandMascot/{MascotBehaviorState,MascotPlaybackOwnership,MascotConfirmationMotion,MascotNoticeState}.swift -o "$out/header"
"$out/header" "$lib" "$out/nav"
python3 Movies.py "$out" "$out/preview" --c2
```

重建第一轮四版对照使用九月归档的动画文件，还需仓库现有 arm64 离屏 Rive 工具和本机 RiveRuntime.framework。换机器需核对搜索路径。Rive 去掉预热的 5 帧，浅深色各 780 帧，随机注视方向可能与 Metal 不同。

```zsh
python3 Reference.py "$out/reference"
"$out/export" "$lib" "$out" 512 1 a
"$out/export" "$lib" "$out" 512 1 b
python3 Movies.py "$out" "$out/classic"
```

## 验证范围

- Mac GPU 在 84、111、126、167 像素画板上检查 33,072 帧，覆盖 A、B、C、C2、两套主题、快速中断与 C2 短片。最小留白分别为 1、2、3、4 像素。检查边界及内部对比像素，1,360 次交接当下的前后画面逐像素一致。另在 84 像素画板快速切换 14,400 帧，并抽查 90 组紧邻抱星交接时刻的画面。可读性和动作观感仍需人眼判断。
- 同一份 Metal 库导出 C 和 C2 时，两套主题最后 3 秒共 180 帧像素相同。与上一轮旧编译产物比较，少量抗锯齿边缘存在量化差异。没有以此推断主程序与试演的画面一致。
- Xcode 27.3 编译本地试用版、校验签名，离屏检查窗口布局、MTKView 暂停恢复和 48 个静态姿势。iOS 26 arm64 核心 Swift 类型检查、设备 Metal 编译与链接通过。对照页已核对五段内嵌视频与导出文件一致，在桌面及 375、390 像素宽度下检查深浅色、点缀切换、暂停、逐帧、放大、短片及回到原片段。
- Apple M5 对 C2 浅色预热 60 帧后，记录 780 帧单个离屏命令缓冲区的 GPU 起止时间差。126、167、512 像素的 P95 分别约 0.078、0.024、0.090 毫秒。结果有调度波动，不含呈现、UI 和系统能耗，无法用于比较 Rive 或判断 iPhone 帧率。
- 独立试演阶段未替换生产渲染器、构建主程序、启动 iOS 模拟器或部署真机。设备上的小尺寸可读性、返回手势取消、滚动、低电量与实际帧率仍待验证。
