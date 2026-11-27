# 历史设计预览（已废弃）

2026-10-09 当前入口已改为任务列表长按菜单“安排到多个日期”，独立 Sheet 复用创建 / 编辑页日历，支持点按、滑动多选与按周连接的连续日期胶囊；普通创建 / 编辑仍为单选。本轮实体设备签名构建通过，纯日期选择逻辑 5 项测试通过；最新 Debug 2.0（61）已覆盖安装到真机；锁屏阻止启动和实体设备测试，实际 UI 待解锁后验收。下方 HTML / 图片及“原生 App 实现”段落描述的是已撤销的创建页批量方案，仅保留为历史记录；多时间加号、触点装饰等不代表当前 App 交互。最新事实见 docs/PROJECT_MEMORY.md。

# 批量安排设计预览

## 历史原生 App 实现（2026-10-09，已撤销）

已接入普通待办创建页的日历多选、连续胶囊与微交互；已有待办编辑仍单选。批量保存复用现有单任务创建服务，部分失败仅重试尚未保存的 UUID，取消不删除已成功项；默认一天一次，时间行加号可追加一次安排，不同日期次数不同则分两次创建。不新增数据库 schema、定期规则或批量模式入口。生产代码、语义与长期记录见 `docs/PROJECT_MEMORY.md` 最新条目。

验证：`swift test --package-path /tmp/together-calendar-logic-tests` 执行同一纯领域源码的 5 项测试通过；Xcode 27 beta 3 generic iOS 无签名 `build-for-testing` 及实体 iPhone 签名 `build-for-testing` 通过；实体设备 `test-without-building` 定向执行 `TaskCreationScheduleTests` 与创建失败 / 重试 / 取消 / 关注回归，9 项全部通过。日志及 xcresult 在 `/tmp/together-calendar-batch-*`。Debug 2.0（61）已通过 devicectl 覆盖安装并启动到连接的实体 iPhone“猪皮小狗”，没有卸载或改写真实任务；未启动 Simulator。实际 UI 与触觉仍需用户验收，构建 / 单元测试不代表 UI 手感已验收。

Apple Retrieval Evidence：query=`SwiftUI DragGesture calendar range selection simultaneous gesture sheet scroll interaction animated selection background reduce motion`，命中 keys：无，实际采用记录：无，检索结果：`无需 Expert Delta`。按 Apple 官方 DragGesture 的本地坐标与 GestureState 自动复位语义实现，范围规则独立于 View。沿用项目既有 SwiftUI / Apple 规范与 axiom-swiftui 的手势参考。

## 日期多选动画预览（2026-10-09）

`calendar-motion.html` 是独立动画预览，地址：http://127.0.0.1:8768/calendar-motion.html 。默认播放约 8.4 秒的同周延伸、反向缩回、再延伸与松手停稳；支持重播、暂停、慢放、进度拖动、跨周与手动点按/拖动。播放控件与触点仅用于演示，不代表新增产品控件。`calendar-motion.gif` 是聚焦日历的循环动图，未模拟系统触觉。

源文件为 `calendar-motion.jsx`、`motion-preview.jsx`、`calendar-motion.css`；`node design-demos/together-batch-create/build-motion.cjs` 构建自包含 HTML，保留 v2 静态预览。按行渲染胶囊，仅末端位置和宽度做 100ms 短过渡，日期文字即时更新；当前触点轻微收紧、松开恢复。拖动使用初始选择集作为基准，回拖恢复本次范围外的原有选择，日期边界保留 4px 容错。

`render-motion.cjs` 验证同周 1→5→3→5 日期变化、胶囊宽度、触点中心对齐、跨周分为两段、手动回拖、松手复位、深色、375px 以及 Reduce Motion；检查结果见 `motion-verification.json`，控制台错误为零。预览直接展示完整面板，避免初始 Sheet 位移影响触点几何。已查看关键帧，本轮为局部自查，未独立评审；未启动 iOS Simulator、未修改 App 源码，真实触摸与触觉仍需后续真机验收。

## 当前版本：轻量日历多选（2026-10-09）

用户最新方向的产物为 `calendar-v2.html`、`calendar-v2.png` 与 `calendar-v2-dark.png`；旧稿保留以便对比。预览地址：http://127.0.0.1:8768/calendar-v2.html 。

依据当前 `TaskEditorSharedComponents.swift` 中的 Sheet、月历和尺寸常量复核：保留六周七列日历、月份/年份、上月/Today/下月、时间和提醒，不新增 Sheet 标题、拖拽指示线、完成按钮或批量模式入口。根据用户最新反馈，2026-10-09 已删除“批量安排”按钮，日历默认支持多选，Sheet 恢复原有紧凑高度。

点按切换选中；滑动按开始日期到当前日期的连续区间选择，跨周也按自然日期覆盖。从已选日期开始滑动则取消区间。月份导航保留已选日期，未增加边缘自动翻月。同一行的连续日期使用实色长胶囊连接，端点为圆角；跨周在每行边缘封口，断开的日期不连接，单个日期仍是圆形。

已移除批量按钮、安排组、天数次数摘要、点按/滑动说明、另一组入口与创建页重复摘要。默认选中一天；点击日期即选中/取消，滑动直接添加/取消连续日期。单日期/单时间槽创建一条普通任务，选中多天或多个时间槽自然生成多条，选择为空时禁用创建。时间行继续支持多个时间槽；所选日期共用当前任务内容、时间与提醒。不同日期需要不同次数时分两次批量创建。本轮只是设计预览，未将此语义写入 App 规格或源码。关闭 Sheet 保留创建草稿，真正入库仍须等待创建页明确提交。

运行 `node design-demos/together-batch-create/build-calendar.cjs` 重新生成自包含 HTML；运行 `node design-demos/together-batch-create/verify-calendar-v2.cjs` 验证并截图。本轮检查胶囊连接与跨周封口、零散日期、无批量按钮、无需模式切换的点击/滑动选中与取消、空选择禁止创建、月份切换、3 天各两次生成 6 条结果、面板完整显示、375px 窗口和 Reduce Motion。结果见 `calendar-v2-verification.json`，已人工查看实际效果图，并刷新用户当前浏览器标签页。仅验证 HTML，尚未验证 SwiftUI、真实触摸和系统 Sheet 手势竞争；提醒未接入通知调度，未修改 App 源码或真实数据。以下旧稿记录作为历史，不代表当前方向。

2026-10-08。用户请求的前端效果预览；未修改 App 源码、产品规格或真实数据。

## 设计方向

- 用户任务：一次安排有限日期内的多个相似待办，允许各天数量不同。
- 沿用现有创建页，入口放在日期面板底部“安排多个日期”。普通创建无需经过额外菜单。
- 批量面板显示日期、数量与按需展开的时间/提醒；五天例子采用 2、2、2、1、1，共 8 条。
- 返回创建页后显示“5 天 · 8 条任务”和日期范围；底部日期胶囊只显示“5 天”，保存按钮显示“创建 8 条”。
- 已有普通任务菜单增加“复制任务”；复制内容带入创建草稿，再修改或批量安排。
- 原型使用系统字体、中性色、现有品牌小球素材、克制的 baby blue 操作表面，以及标准 IosFrame 安全区。
- 主动作短按反馈、面板进入/退出与初次出现采用轻量过渡；Reduce Motion 关闭动画。

## 查看

直接打开 `index.html`，所有运行依赖与品牌图片已内嵌。也可以访问本次启动的 http://127.0.0.1:8768/ 。顶部可以切换三屏总览、完整流程、复制入口、深色和放大字号。

`overview.png` 是浅色三屏效果图；`overview-dark.png` 是深色三屏效果图；`batch-detail.png` 是批量面板放大图；`copy-entry.png` 是复制入口。其他截图覆盖大字号、窄窗口与面板动画的开始/中间/结束状态。

## 原型范围和验证

这是独立 HTML 设计原型，页面中使用虚构示例任务。演示的日期选择限定为 10 月 9—13 日；提醒控件只表达视觉与可选项，未接入通知服务；任务结果只在当前前端会话内展示。完整日期选择、保存失败重试和数据库写入尚未实现。

运行 `node design-demos/together-batch-create/render.cjs` 可重新截图及验证。本次检查五天布局完整显示、数量 10→8、逐次时间输入、8 条结果/5 个日期、复制预填、375px 窗口横向溢出、深色/大字号和 Reduce Motion，结果见 `verification.json`。已人工查看实际渲染截图并修正窄窗口溢出与深色外框；大字号允许面板内容滚动。未做独立设计评审，本轮用于确认设计方向；未验证 SwiftUI、键盘和物理设备交互。

生成源为 `app.jsx`、`styles.css`；`index.html` 是自包含交付文件。React 18.3.1、ReactDOM 18.3.1 和 Babel standalone 7.26.9 来自对应 npm 包的 unpkg 分发。品牌小球来自仓库 `Together/Assets.xcassets/BrandMascot/MascotIdle.imageset/idle.png`。设备框复用 huashu-design 的 `assets/ios_frame.jsx`。
