# DEVELOPMENT_GUIDELINES.md

## 1. 文档职责
- 本文件是项目「一起 / Together」的唯一工程规范主文档。
- 负责：技术约束、架构原则、数据策略、工程组织、测试与验证要求。
- 不负责：产品范围与页面需求；这些以 `PRODUCT_SPEC.md` 为准。

## 2. 技术约束
- 平台：iPhone only。
- 技术：SwiftUI 为主；仅在 SwiftUI 无法合理实现时，局部使用 UIKit。
- 环境：Xcode 26.2，Swift，iOS 18+。
- 当前阶段：纯单人 Todo，迁移到本地 SwiftData + CloudKit private database。
- 长期方案：Apple-only 数据栈；不得继续引入 Supabase、RevenueCat 或其他第三方后端作为核心链路。
- 页面必须支持 SwiftUI Preview 和 mock data。
- 开发时就考虑深色模式、Reduce Motion 和安全区域。

## 3. 代码与 API 约束
- 优先使用 Apple 原生 API 和系统能力，谨慎引入第三方库。
- 不再新增 Supabase、RevenueCat、第三方登录、第三方同步或第三方订阅 SDK 使用。
- Swift 代码默认按 Swift 6.2+ 的现代写法执行；优先 `async/await`，不要继续新增 closure-first 异步接口。
- 默认假设严格并发检查会持续增强；共享状态优先使用 `@Observable`，并优先结合 `@State`、`@Bindable`、`@Environment` 传递。
- 若项目未启用 Main Actor 默认隔离，`@Observable` 类型默认补 `@MainActor`。
- 除非处于低层兼容或历史包袱场景，不新增 `ObservableObject`、`@Published`、`@StateObject`、`@ObservedObject`、`@EnvironmentObject`。
- 不继续新增 `DispatchQueue.main.async` 这类旧式主线程调度；需要切回主线程时优先使用现代 Swift Concurrency。
- 除非属于不可恢复错误，不允许新增 force unwrap 和 force try。
- 优先使用现代 Foundation API 与 `FormatStyle`；不要继续新增 `DateFormatter`、`NumberFormatter`、`MeasurementFormatter` 作为常规方案。
- 字符串、数字、日期格式化默认使用 Swift 原生格式化能力；禁止继续新增 `String(format:)`。
- 文本搜索若面向用户输入，优先使用 `localizedStandardContains()`。
- 文件路径与 URL 处理优先使用 `URL.documentsDirectory`、`appending(path:)` 等现代 API。

### 3.1 SwiftUI 具体规则

- 导航小球的运行实例与唯一真实渲染视图由根级持有，编辑 presentation 身份决定页面交接。原生导航栏注册布局锚点，主页另设独立触摸控件，同一视图在转场期间移入当前 window 的非交互层，结束后归入目标锚点；旧页面释放不得关闭新会话。异步资源加载、输入同步与短反馈消费只有一个所有者。导航交接保留播放姿态；后台、锁、Reduce Motion、低电量及热状态降级继续停止播放并丢弃过期反馈。修改提示只由应用服务保存成功后的实际前后可编辑字段变化产生，反馈不是任务数据真相。
- 优先使用 `foregroundStyle()`，不要继续新增 `foregroundColor()` 作为常规文本/图标着色方案。
- 优先使用 `clipShape(.rect(cornerRadius:))`，不要继续新增 `cornerRadius()`。
- 导航统一使用 `NavigationStack` + `navigationDestination(for:)`，不新增 `NavigationView`。
- 除非明确需要点击位置或点击次数，否则点击交互优先用 `Button`，不新增 `onTapGesture()`。
- 不使用 `Task.sleep(nanoseconds:)`，统一使用 `Task.sleep(for:)`。
- 不使用 `UIScreen.main.bounds` 读取布局空间；优先走安全区域、容器尺寸和现代布局 API。
- 复杂视图片段不要长期堆在 computed property 中，优先拆成独立 `View` 结构体。
- 优先使用系统动态字体，不要随意写死字号。
- 图片按钮默认同时提供文本，避免做成不可读的 icon-only 交互。
- 非必要不引入 `GeometryReader`；优先评估 `containerRelativeFrame()`、`visualEffect()` 等新 API。
- 列表与滚动场景避免 `AnyView`。
- SwiftUI 中避免直接使用 UIKit 颜色。
- 只要实现自定义动画，必须由单一交互会话和显式状态驱动。涉及控件连续展开或跨页面衔接时，参照[连续形变与页面转场](#连续形变与页面转场)。
- 待办主列表以稳定任务 UUID 记录展开行。行内只挂载只读文字、子任务按钮和共用属性栏，不接管小球，不占用新建或全屏详情草稿。展开状态与 `ScrollPosition.scrollTo(id:anchor:)` 在同一动画事务内更新。`TodoDisclosureScrollBehavior` 根据顶部日期栏底边和 `HomeBottomBar` 渐隐区顶边计算可见高度，再留 24pt。对显式 `.bottom` 请求扩展目标下界并清除锚点，已可见行不动，超高行优先显示末尾操作栏。保留 64pt 滚动余量，短列表展开前即可响应滚动。展开前记录紧凑列表的可滚动范围，展开时只记录越界时所需的内容高度和回位目标。收起事务解除行 ID 锚定并禁用自动偏移调整，仅在越界时临时保留展开列表高度，回位完成后再释放。滚动范围按内容高度减容器高度计算，不再叠加安全区。使用顶部日期栏且不超过 16 条时直接布局，避免超高卡片影响懒加载的高度估算。`HomeTimelineRow` 在同一位置保留备注，仅切换紧凑摘要。`TodoDisclosureMotion` 使用 SwiftUI 原生过渡。新增内容整组应用一次 5pt 模糊，操作栏单独应用 6pt 模糊。两组共用渐变遮罩，随行高自上而下显现。截图速览锚点保留在缩略图背景。`TodoDisclosureMask` 用等量正负内边距保留模糊范围和行高，两端渐变与实色段在不透明区重叠 1pt，避免亚像素接缝。保留操作栏外层容器，仅在展开状态切换时通过 `transaction(value:)` 设置独立时序，属性修改沿用原控件动画。避免逐帧向环境传递进度、逐条模糊子任务或测量行高。小闹钟挂载时显式触发一次 `KeyframeAnimator`，首段静止半个展开时长。「编辑」入口始终进入独立详情。`HomeViewModel.submitQuickChange` 按任务维护 `TodoQuickQueue`，在界面立即呈现待写字段，再按序调用应用服务。提交结束移除对应批次，失败时保留后续点按并提示错误。点其他行时首次点按只收起，收起不取消写入。进入详情、完成任务或切换关注前等待该任务的在途修改。日期、时间和提醒在面板内暂存，收起时只提交实际变化。关注沿用独立的 `setTaskFollowed`。展开及左滑切换紧急时，`TodoTimelineHold` 仅固定时间线的分组、排序、逾期归属和行身份。卡片按收起事务的 `.removed` 回调释放，旗标按操作区关闭释放，均等待在途写入。重新展开后旧回调失效。
- 全屏详情的来源内容与详情 route 共享稳定任务 UUID，由根级 `fullScreenCover` 的 `.matchedTransitionSource` / `.navigationTransition(.zoom)` 负责页面连续性。`TodoInlineSurface` 在卡片背景之后、外边距之前标记整张待办或定期卡片为转场来源。来源沿展开圆角裁剪，投影独立放在来源背后，使用同一圆角轮廓挖空内部后淡入淡出，避免底色尚未完全显现时整卡发灰。底色、描边和投影跟随展开事务淡入淡出，收起完成后移除，卡片转场来源保持挂载。截图以标题为来源。外层全宽行继续负责布局、命中与 Swipe；不得复制来源内容、测量逐帧 frame、叠加列表景深或自定义 viewport 驱动。
- 动画关键路径禁止同步保存、重查询、重排序或无关重布局。详情与创建的转场只负责视图层级连续性，不承载持久化阶段；保存成功后才关闭页面，失败保留当前编辑会话。转场和列表显现均不得引入键盘 / 滚动坐标监听或逐帧 Observation 写入。
- 动画技术按效果、稳定性、帧率与可中断性选择，可使用 SwiftUI、UIKit 或 Core Animation。任务详情保持单一 SwiftUI 编辑器所有权；只有真机 Instruments 证明明确热点需要处理时才做局部优化，不能为技术偏好复制 SwiftUI 文本、控件或任务身份。
- 首页 `AmbientParticleHost` 在根级保留唯一运动相位和暂停策略，单个 stitchable Metal `colorEffect` 只绘制在当前待办或定期标签页的画布内、滚动内容下方，避免被 `TabView` 自身底色遮挡。切换标签不重置相位，不在多个标签内并行绘制。浅色分支使用约 `12%` 活跃单元、约 `0.5...1.1pt` 主半径和约 `22%...32%` 单点不透明度，以更少、更清晰的冷银灰点匹配深色分支的感知显著度；浅色累计 alpha 上限约为 `32%`，深色现有密度、尺寸、色彩和不透明度保持不变。着色器每像素固定只计算四个当前网格单元，禁止恢复参考实现的 `4 × 3 × 3` 邻域搜索；刷新上限为 `60fps`，不得跟随 ProMotion 提升到 `120fps`。持续时间只进入 GPU uniform，不向 Observation 写逐帧状态，不读取滚动 offset，也不得使用 CPU 粒子数组、Canvas 粒子循环、模糊、发光或多级离屏合成。
- 动态背景必须在页面不可见、场景失活、Reduce Motion、低电量及严重 / 临界热状态下暂停持续刷新；停止完成后 `TimelineView` 必须进入 paused。性能降级顺序固定为“四层降三层 → 降低密度 → 降至 30fps”；如真机仍出现可感知卡顿、持续升温或能耗显著上升，默认关闭效果，不以视觉偏好覆盖性能门槛。
- 任务完成标记由 `TaskCompletionMark` 统一绘制，首页异步预编译 `TaskCompletion.metal`。SwiftUI 只插值局部进度，静止时使用矢量图形，不启动逐帧计时器。主任务复用 ViewModel 的保存成功反馈窗口，列表刷新按任务保留仍在播放的行。截图页只暂存点击时的卡片，防止 SwiftData 查询提前切换分类，其他卡片和已删除记录仍随查询更新。子任务沿用各入口的即时状态或编辑草稿，动效不触发写入。
- 待办展开行的 `SubtaskFeedback` 只从 `timelineDraft` 读取子任务进度。每次本地勾选由 `SubtaskMotion` 记录子任务 UUID、独立点按标识和单调时钟起点。只有展示计数等待光点抵达，持久化和无障碍数值不等动画。取消、回滚、收起或离开页面时丢弃无效反馈。文字使用 `Text.LayoutKey` 获取换行和末行落点，飞行与圆环共享行内锚点。SwiftUI 局部插值驱动 `SubtaskStar.metal`，不按帧读取滚动位置或更新业务状态。静止时只保留原生文本、圆弧或 `StarCatch` 图片。
- 待办行内勾选保存成功后，最后一笔达到 500ms 时复用菜单的完成数查询。计数来源始终是当天的查询结果。浮动增量同时受本地成功次数和当天计数净增量限制，恢复、同步、跨天和其他入口不会单独触发。导航栈上层按可见胶囊计数的全局中心定位，只有提示存续期间为字形启用局部 Metal 图层。
- `HomeTimelineRow` 使用 TitleBadgeCenter 锚点，在标题展开按钮上方并排放置取消紧急和取消关注按钮。标题旗标通过 clearTitleUrgency 提交关闭值，已展开时沿用卡片原有的位置保留状态。标题、快捷栏与滑动入口共用 `HomeViewModel.setTaskFollowed`，先确定目标状态，等待快捷写入完成后再校验，重复请求相同状态时跳过写入。展开行新增小球由 `TitleBadgeArrival` 在 44pt 局部区域内形变，最大采样偏移 12pt。已关注行首次挂载直接显示静止小球。取消紧急或关注时临时占位保留标题宽度至收缩淡出结束，重新开启或回滚时取消移除。左滑接管小球时只展示操作区的反馈。
- 任务左滑按手势速度调整拖动阻尼，松手判定仍使用原始位移和速度。iOS 27 待办在原生右滑修饰器内侧识别左滑，定期只挂载原生右滑。自定义侧滑由列表内的 `TaskSwipeSelection` 按任务 UUID 通知原行和目标行。首次拖动期间保持任务行可命中，不能根据拖动位移切断触摸。松手展开后才停用内容层，改由外层处理反向收起和操作按钮。iOS 26 由外层统一处理双向手势。操作区与标题共用任务行的局部坐标和 `.taskTitleCenter` 对齐线。关注与紧急均立即提交，标题侧的 `SwipeTitleSlot` 只负责预留位置与报告落点。旗标与小球分别从操作区尾侧 29pt、79pt 处出发，共用弹性形变与收缩退场，旗标在落位前切到标题同款实心图形。行复位、旗标退出和 26pt 小球的水平位移由 SwiftUI 原生插值。拖动、停靠和反向收回时，图标的等比缩放、位置与透明度由任务行插值后的位移决定，不单独计时。停靠时共用轻微回弹，图标变换不影响 44pt 命中区。滑动阶段不启用 Metal。点按关注时只在 44pt 小球区域形变，飞行时最大采样偏移 5pt。取消关注立即提交，标题与滑动操作区复用 `TaskBadgeDeparture`，Metal 只做局部压扁与拉伸，最大采样偏移 6pt。SwiftUI 以中心为锚等比收缩，保持命中区和布局尺寸不变。小球落位或淡出、行复位完成后无动画移除操作区。交接时不延迟写入、不逐帧测量标题、不复制文字。写入回滚、滚动和场景中断时以任务实际状态为准。
- 待办与定期任务删除不建立专属视觉动画会话：触觉后立即调用 repository / application service，持久化成功后由 ViewModel 在单次 SwiftUI `withAnimation` 事务中同步移除本地展示项，失败保留原行并呈现错误。View 只用待删除 ID 选择原生 `opacity + move(edge: .top)` removal transition，正常时钟约 `200ms`，Reduce Motion 仅约 `120ms` 淡出；不得引入延迟等待、多阶段状态机、逐帧 Observation、Metal shader、CPU 粒子、全屏合成层或拆分持久化与呈现提交，列表收拢继续由真实数据与 `LazyVStack` 身份管理。
- 提醒投递方式是设备级全局偏好，由 `ReminderSchedulerProtocol` 统一读写，默认 `.alarm`；普通待办与定期任务调度不得再读取各定期规则 JSON 中的旧 `reminderDelivery` 作为行为真相。旧字段只为历史 Codable 兼容保留。冷启动和后台维护不得主动弹出 AlarmKit 授权；未授权、拒绝或系统不可用时必须降级为本地通知。用户在 Profile 授权或切换投递方式后，应重建当前空间内已有待办与定期提醒。
- 首页任务流保持不挂载 `.refreshable`；加载与同步继续使用现有 ViewModel 生命周期和显式刷新链路，不在滚动顶部新增竞争手势。
- 全屏任务详情由根级 `fullScreenCover` 打开，并在模态内拥有独立 `NavigationStack`。进入全屏时列表行保持当前布局，以 `TaskDetailRoute` 和稳定 UUID 标记待办卡片、定期卡片或截图标题的 matched transition source；全屏详情使用单一 `ScrollView`、系统语义背景和详情专用编辑组件，不得把 `HomeTimelineRow`、`HomeInlineTaskDetailCard`、`RoutinesTaskRow` 的展开态、Morph 测量区或 cascade 布局直接作为页面正文。不解析或写入 `UIScrollView.contentOffset`，不主动滚动、不复制任务表面、不改变其他任务的 scale / blur / opacity。进入目的页前由对应 ViewModel 建立唯一编辑 Draft；View 只持有输入、焦点、当前编辑子任务等局部视觉状态，业务 Draft、保存和完成语义继续由 ViewModel / 应用服务承载。标题编辑器首帧稳定挂载。全屏详情在页面挂载后一帧请求 `FocusState`，不等待 `viewDidAppear`、不使用固定延时或键盘通知。全屏详情中的叉号、VoiceOver Escape 与系统交互式关闭直接放弃尚未确认的 Draft。全屏右上角勾号只在标题非空且标题、备注、子任务或属性 Draft 相对已保存任务发生实际变化时启用，并在提交前统一刷新标题、备注、现有 / 新增子任务的输入法组合文本。编辑器刷新组合文本和未提交子任务后回调，再开始保存。保存 / 完成关闭期间锁定操作，全屏详情使用 `interactiveDismissDisabled`，保存成功才关闭详情，失败留在当前页；完成动作同样先刷新输入并保存。待办与定期底部属性轨道都使用 `safeAreaBar`，每个胶囊按固有内容宽度保留至少 `8pt` 水平内边距，整组可放下时自然排列，不足时由 `ViewThatFits` 回退为单行横向滚动；不得用可压缩的等分 frame 包裹固定宽度文字。待办日期 / 时间 / 提醒按各入口使用轻量 Sheet，定期周期 / 目标日 / 目标时间 / 提醒使用一个轻量 Sheet 宿主，按冻结的入口直接显示日期、时间或提醒内容，并只更新当前编辑 Draft。每个入口使用独立、稳定的属性 source ID，`matchedTransitionSource` 只包裹 `34pt` 可见胶囊而不包含外围 `44pt` 命中区。点击时必须把输入焦点状态与 source 一并冻结到本次 presentation：没有输入焦点且未开启 Reduce Motion 时，Sheet 根视图按本次来源使用系统 `.navigationTransition(.zoom)` 打开并返回；存在输入焦点或开启 Reduce Motion 时，本次打开和关闭成对使用 `.automatic`，避免胶囊随键盘安全区下落后再从错误位置 Zoom。不得在 Sheet 已呈现后切换转场策略，也不得用键盘通知、高度读取、固定延时、`matchedGeometryEffect` 或逐帧几何复制该效果。普通字号的紧凑 detent 必须在 Sheet 根层按实际内容高度计算，辅助功能字号改用可滚动 `.large`，不得把 presentation sizing 只挂在条件分支内。定期目标日 JSON 规则允许月度 `weekdayOfMonth` 与月 / 季 / 年 `lastBusinessDay`，新增 case 不修改 SwiftData 字段；计算器必须约束候选日期仍位于当前周期，切换周期时 ViewModel 统一归一化或清除不兼容规则。
- `AppRouter.isProfilePresented` 单独控制首页上方的设置 `NavigationStack`。打开时屏蔽底层触控和辅助功能焦点，暂停首页小球。关闭不重建首页，不改标签或回顶计数。根路由重置会关闭设置。设置不再挂入首页导航路径，子页继续使用 `ProfileRoute`。
- 首页 `TabView` 承载页面并隐藏自带标签栏。根导航栈首页内的 `HomeBottomBar` 通过 `safeAreaBar` 同排放置 SwiftUI `HomeTabBar` 和独立加号。`HomeTabTouch` 只在左侧标签栏内管理按压和拖动预览。松手确认或无障碍激活时由共享底栏调用 `AppRouter.selectTab`，由 `currentSurface` 决定实际选中状态与创建类型。栏外松手、手势取消、拖回原标签或拖动期间路由改变均不提交。`HomeTabBar.activate` 在用户确认时提供一次触感。根导航标题、副标题和 `TabView` 直接读取同一 `currentSurface`，切换时不保留退场页或设置延时。仅再次点按当前标签触发回顶，程序跳转不得触发回顶。待办时间线、日期栏与小球共用 `HomeTimelineContent`，任务、日期、快捷操作、位置保留或提醒偏好变化及跨越临期、到期、自然日边界时重新生成。定期列表与摘要共用 `RoutineCycleList`，每项只查一次本期完成状态，未完成行排在已完成行之前。右侧加号通过根视图的 `createTask` 调用 `openComposer`，使用当前页面对应的创建类型。禁止用空白标签拦截选中事件来模拟加号。独立加号为创建页的 `matchedTransitionSource`，在 iOS 26 和 27 均执行 `.zoom`，Reduce Motion 下使用 `.automatic`。批量操作单独使用 `.bottomBar`。预分配最终 UUID 创建对应 ViewModel 的内存会话，再通过根级 `fullScreenCover` 打开共享 `TaskCreationView`。创建期间不得向根 `ScrollView / LazyVStack` 注入临时任务、不得复用任务详情 route、不得复制列表焦点景深。创建页使用单一 `NavigationStack + ScrollView`、系统语义背景、带明确无障碍名称的原生叉号取消 / 勾号添加 toolbar 和 `FocusState`；待办与定期分别沿用既有创建会话及应用服务。属性轨道必须只有一个交互实例，由底部 `safeAreaBar` 常驻承载并随系统键盘安全区移动，不监听键盘通知、不读取键盘高度，也不在正文与底栏之间复制或切换控件；待办子任务必须位于属性轨道上方。紧急与关注只更新待办创建会话，并在同一次创建事务中持久化，关注成功后复用既有 Live Activity 协调器。提交必须先刷新输入法组合文本、校验标题并锁定重复请求；保存成功后 finalize 会话、关闭页面并由 ViewModel 在最终位置标记一次真实行插入动画，失败保留 UUID、输入和错误。取消直接 discard 内存会话且不写库；保存期间禁止交互下拉关闭。
- 创建页子任务插入只依赖 `TaskSubtaskDraft.id` 的稳定身份和一次局部 `withAnimation`；输入框及尾部操作槽位不得因插入或清空文本被重建。日期时间 Sheet 的连续选择只写入 View 本地 pending draft，必须在 `onDismiss` 后用一个动画事务更新业务创建 Draft，避免 Sheet 与父级胶囊同时争用布局动画。日期、时间与提醒分别作为稳定的系统 Zoom source；点击时冻结本次 source 与是否允许 Zoom，目的 Sheet 在整个打开 / 关闭周期内保持该策略。定期创建现有 `Menu + compact DatePicker` 结构不为追求转场改成第二套 Sheet。
- 已有待办详情和定期详情的时间入口共用 `TaskTimePickerSheet`。每个 `TaskTimeWheelColumn` 使用独立的竖直 SwiftUI ScrollView、等高行和内容内首尾对称留白。`TaskTimeWheelLayout` 将系统预测落点吸附到整行偏移，点击、辅助功能、首次定位与停稳选值共用相同行距。中断惯性后若有残余偏差，按最近行校正。滚动几何只发布最近行号，轻柔景深由 visualEffect 根据视窗中心距离计算。七行数字的绘制与点按命中共用同一套纵向偏移计算，视觉行距的变化不能改变吸附位置或逐帧发布偏移。Sheet 实测内容高度，计入底部安全区后上下等距。未设置提示位于预留的底部空间，不改变面板高度。初次定位与字号变化不写草稿。

- `TaskTimeWheelSelection` 在任务所属自然日内提供 5 分钟选项，跳过不存在的夏令时时刻，重复时刻只选第一次。定期详情通过 `PeriodicTimePickerValue` 的中性日历保留完整 24 小时选项。沿用 `ExistingTaskScheduleDraft`、`HomeViewModel.updateDraftSchedule` 与定期编辑草稿，保留修改时的提醒提前量、清除时间时移除提醒的语义。待办日期时间 Sheet、创建和其他轻量入口保持各自现有控件。

- 定期紧凑行只显示任务摘要。展开时复用 `TodoInlineSurface`、`TodoDisclosureMotion` 和 `PeriodicTaskAttributeFooter`。行内面板的临时选择与全屏编辑草稿隔离，关闭后由 `RoutinesViewModel.submitSchedule` 按任务串行写入，长按清除直接提交。写入使用最新标题和备注。编辑、完成、推迟和删除等待该任务属性写入结束。改周期期间保留当前卡片，收起或切换周期、标签后释放。
- 定期日期选择的选项映射集中于 `PeriodicSchedulePickerValues`，横滑与程序定位属于 `PeriodicDayStrip` 的局部展示状态。居中节点只发布 Bool，visualEffect 只改变明暗，不发布逐帧 offset、不缩放日期。仅用户拖动 / 点击 / VoiceOver 调整写编辑 Draft；打开、周期重建、菜单定位和清除期间屏蔽滚动回写。月度旧 dayOfPeriod(31) 仅映射到月末显示，未操作前不改存储规则；特殊历史规则必须保留为有效选项。活跃 Draft 存在且规则为空时，不能以空值回退到持久化任务的旧规则。

- 定期日期带的月 / 季数字采用视窗七等分槽宽，至少 44pt 并适配字号，同一视窗内位数变化不改变槽宽。有限日期集使用 HStack 以精确测量可变视窗下的内容宽度，避免 LazyHStack 估宽残留导致边界偏移。ScrollPosition 在首次有效布局及视窗 / 字号变化时显式按中心重新定位；不移动箭头、不重建滚动容器，程序定位不回写 Draft。年度五个快捷值仍由 PeriodicSchedulePickerValues 提供，界面直接调用既有 Draft 更新方法；既有非快捷规则只回显、不主动替换。

### 3.1.1 品牌小球运行边界
- 冷启动的最短展示时间由 AppLaunchPresentation 管理，AppBootstrapper 完成身份判断后立即更新阶段。开屏和首页共用 TogetherApp 持有的 MascotPlaybackSession，开屏只注册视觉锚点，不获取编辑所有权。MascotLaunchFace 在原有 artwork 内复用底栏 TaskFollowMascotEyes 的右上视线，暂时隐藏常规静态图并暂停 Metal 绘制。移动后半段由 Core Animation 插值到正视眼型，落位后交回常规表情。首页在开屏下方布局，同一窗口的导航栏几何就绪后由 MascotVisualTransfer 接管位移与缩放。未取得可用落点或禁止移动时直接交还首页，启动流程不等待锚点。
- 主 App 的小球由 Swift 和 MetalKit 绘制。正式入口为 `Together/Features/BrandMascot/Metal/Mascot.metal`，主程序的默认 Metal 库提供 OneTwo、Theatre 和 Duet 三组顶点与片段函数。工程不依赖第三方动画运行库，历史工程及试演仅存放于 `docs/design/brand-mascot/`。Widget 与灵动岛复用 `TaskFollowMascotView` 的静态矢量图，扩展不创建画布。
- 根级 `MascotPlaybackSession` 持有唯一导航角色。`MascotVisualTransfer` 在同一个 `MascotArtworkView` 内协调 `MascotRuntime`、`MascotCanvas` 及开屏、确认两处原生眼型。首页与全屏编辑的原生 toolbar 提供真实布局锚点，绘制层始终不参与命中。移动期间把同一视图暂移到当前window的非交互UIView承接层；入场在真实目标几何就绪后只启动一次 UIKit 属性动画，以原生转场时长作为节奏依据，原生 coordinator 观察取消；全屏返回由 animateAlongsideTransition(in:) 协调，待办行内展开保持首页锚点与播放所有权。入场启动前检查 UIView.areAnimationsEnabled，若布局事务关闭动画，则合并安排到主队列后重新读取几何，且由转场 UUID 拦截过期启动；不能在禁动画事务内启动属性动画。编辑姿态与真实输入在获得编辑所有权时立即生效，onDock 只确认实际挂载，不再控制拿笔时机；页面 didAppear 和坐标状态完成不能替代实际停靠。结束再归入对应锚点；颜色更新不重建角色。首次目标frame通过presentationController最终frame映射，不能使用处于Zoom中的窗口坐标作为终点。
- 首页保留 `40pt` 主体；创建/详情仅在原生 principal 导航标题旁持有一个 `30pt` 主体（完整画板约 `41.7pt`），控制器与输入会话身份不随标题或保存状态重建；正文不保留第二份角色实例。
- `MascotBehaviorState` 按编辑、处理、逾期、静候的优先顺序派生表现。输入只来自当前编辑会话真实的文本变更，停顿 0.9 秒转回持笔。12 种待机动作按 0、15、42 秒安静时长分层，随机避开最近三种。普通间隔 6～11 秒，较长动作或故事结束后间隔 11～18 秒。叩叩和藏心只由互动触发。`MascotController` 只保留一个截止时间任务。滚动和减速由 ScrollPhase 在边界上报，延后日常表情。短反馈共用 4 秒冷却，丢弃错过的事件。
- `MascotMotion` 在目标变化时采样正在显示的眼睛和双手，保留书写节奏与被打断的姿态。动画使用画布局部单调时钟。`MascotFrame` 与 GPU 输入同为 14 个 float4（224 字节），含日常动作、手腕与触摸输入，按屏幕时钟绘制，不通过 Observation、布局或业务调用驱动帧。管线由 `MascotPipelines` 按需异步缓存。首帧完成前保留静态素材，原生交接期间保留上一帧。离开窗口停止绘制，后台、应用锁、减少动态效果、低电量及严重或临界热状态下暂停，失败或降级时使用当前主题静态图。恢复时不补播。
- `MascotHomeControl` 在主页右上角单独占用 44pt 命中区。触摸与 VoiceOver 共用会话校验，切页、遮挡、进入编辑或播放许可变化会取消接触。普通松手提供 4 秒标题入口，静态时直接进入剧场。正文的 `MascotPageObservation` 只观察触摸，始终不接管手势，也不延迟或取消控件事件。拖动仅在开始和结束改变页面状态，方向采样直接更新局部弹簧。
- 今日待办加载完成且可见、安静、画布正在绘制时，`MascotStoryBook` 按本地日历选择下一幕。时段以 11、14、18 时和午夜为界，换段至少间隔 20 分钟，或间隔满 2 小时。蝴蝶过后跨天且满 8 小时重开。每次起演后本次会话 90 秒内不重试章节。`MascotStoryRun` 逐场隔离收尾帧的显示回调，要求连续绘制并达到播放截止时间，遮挡、切页或操作打断不记账。仅在本机 UserDefaults 保存上次完播章节、时间和独立回礼时间。
- `HomeViewModel.isFinalCheckToday` 将当天在列表内勾选并保存成功的事件与合并计数版本、空间及任务绑定。行还在划除时允许已保存的完成动画，落位后核对完成时间和操作者。真实 +N 浮起后约 1.24 秒再核对，回礼期间新增今日任务、恢复、改期、切页或接触均使旧事件失效。回礼每日最多完播一次，不修改四幕书签。无计数上浮时不补播。
- 待办小球跟随真实 `HomeCompletionFeedback.pulse`，定期只响应本地完成，截图仅响应 `galleryControl` 的成功完成。子任务沿用行内进度与接星。今日待办进入一段逾期时只擦汗一次。逾期面板本地完成最后一项或全部改回今天才登记放松事件，面板收起后核对日期、数量、在途结果和可见性并一次消费。单项改期走修改提示。切页、后台或锁定使旧结果失效。
- `TaskUpdateFeedback` 比较保存前后快照中的日期、时间、相对提醒、优先级、关注、标题、备注和子任务，定期任务同时覆盖周期和推迟；忽略更新时间等元数据。待办和定期卡片展开时只累计本地保存成功的字段，进入同一任务详情保留累计结果。收起后合并提示净变化，左滑紧急在交接结束后消费。其他详情仅在显式保存成功并返回原生页面后一次消费，其他快捷操作在成功后消费。保存开始捕获反馈 generation，后台、锁定和切换根模式时清除已有事件并拦截在途旧结果；取消、失败、无净变化、完成前保存、创建与同步刷新不产生修改提示。
- 任务结果胶囊由既有 `MascotVisualTransfer` 在原window承接层中承载，`TaskUpdateNotice` 是原生UIView表面，唯一 `MascotArtworkView` 临时移入其左端；胶囊底色、眼色与常规画面共用 `MascotPalette`。胶囊确认期间在同一 artwork 内由 `MascotConfirmationView` 承接原生路径动画：展开期间短淡变归一到双眼，展开完成后保留180ms双眼，再收拢起笔、沿短边与长边画勾；阅读结束后先沿现有路径逆向收笔200ms，再从起笔点舒展双眼160ms并停留180ms，再收缩胶囊，再短淡变交回导航小球。被覆盖时保留交接瞬间的画面并暂停 Metal 绘制；路径关键帧只在阶段边界生成，由Core Animation播放，不向Observation发布帧。`MascotConfirmationMotion` 定义纯几何与绘制顺序；结果替换不重播已开始的勾，收缩中替换从当前呈现姿态接续，取消与系统降级清理路径动画。还原与表情停留期间的延迟收缩由可取消Task和事件UUID共同隔离，任何替换或取消都不得让旧等待收缩新胶囊。`MascotNoticeState` 按事件UUID隔离替换、取消与迟到完成；`MascotPlaybackSession` 仅在实际展开完成后启动可取消阅读计时。原生导航尚未停靠首页时保留最新待展示结果，后台/锁定/导航开始取消。胶囊尺寸来自实际锚点画板中的球体边界，文本测量只在内容/主题变化时执行；UIViewPropertyAnimator同时改变位置与宽度，不缩放文本或眼睛。
- App 内 `ScreenshotCaptureView` 与从首页或设置打开的 `MascotTheatreView` 在导航角色被覆盖时各自使用独立局部画布，共用渲染管线与播放许可。截图等待以选区为标识，重选、输入、拖动和离开取消本次展示，不延后 OCR 或写入草稿。剧场以 `MascotTheatreClock` 控制播放时间，雨、花、蝴蝶共用场景相位，特别篇在同一目标的两个视口绘制。触摸只改变局部弹簧参数。常规请求 30fps，按住及松开回弹期间请求 60fps。降低动态效果时只显示故事封面。离屏验证方法见 [正式小球检查](docs/design/brand-mascot/2026-12-22-flat-metal/Production/README.md)。

### 连续形变与页面转场

- 同一控件在收起和展开之间连续变化时，优先由一个稳定的可见容器承载。需要跨层布局时，原位置可只保留测量占位，避免两份可见控件靠显隐交接。普通菜单、按钮和系统转场能满足需求时直接使用。
- 展开与收回共用同一组起止位置和尺寸。图片展开、圆角形变、局部模糊等微交互优先提交起止状态，由系统动画或 Core Animation 插值，避免 Swift 逐帧计算几何、重排布局或更新业务状态。确需自定义插值时，将 SwiftUI `Animatable` 的计算限制在局部渲染层。文字和图标优先按目标尺寸排版，避免随外壳整体缩放。
- 选项优先使用 SwiftUI 原生控件。需要跨行滑选等交互时，可局部使用 UIKit，按压反馈和触摸命中共用布局数据。玻璃与内容的裁剪遵循[玻璃渲染边界](DESIGN_GUIDELINES.md#玻璃渲染边界)。
- 页面切换优先交给系统导航和交互式返回。使用 Zoom 时，按交互语义选择来源并保持其身份稳定。若要求返回展开态，进入页面前应让来源完成展开，返回完成后恢复展开态，取消返回时留在目的页。
- 按场景检查中途取消、快速连续触发、动态字体和 Reduce Motion。涉及玻璃时补查降低透明度。几何测试覆盖起止位置、中间帧和命中边界，光影与手势衔接以真机表现为准。

### 3.2 SwiftData 与测试约束
- 只要当前模块使用 SwiftData，就优先沿用 SwiftData，不要随手回退到 Core Data。
- SwiftData 必须接 CloudKit private database：不要使用 `@Attribute(.unique)`。
- SwiftData + CloudKit 模型属性必须提供默认值或声明为 optional。
- SwiftData + CloudKit 关系属性默认按 CloudKit 兼容性处理，改动前先确认 optional 与数据迁移影响。
- 允许删除旧 Supabase / 双人 / 付费数据，不要求为旧远端数据做迁移；但本地 schema 改动仍必须能被当前构建安全打开或明确走受控清库路径。
- 单元测试优先于 UI 测试；只有核心逻辑无法通过单测覆盖时，才补 UI 测试。
- 若项目已采用 Swift Testing，新测试优先使用 Swift Testing；UI 测试仍按 XCTest 体系处理。

### 3.3 截图与识别
- 截图识别使用 Vision、本地规则和可用的 Apple 端侧模型，不保留独立导入、相机识别、照片识别或剪贴板入口。
- Vision 请求不得阻塞主线程。
- OCR 结果必须先进入草稿确认流，不允许直接创建真实任务或项目。
- 系统分享的图片由扩展预览并显式确认。扩展原子写入受保护的 App Group 收件文件，主 App 在个人空间就绪、解锁后以稳定 ID 导入。任务与截图附件使用同一 SwiftData 事务，删除任务和删除全部数据须覆盖附件。
- 「截屏记待办」前台 App Intent 以图片文件接收快捷指令的截屏结果。原图和裁切草稿仅在内存中，个人空间就绪或解锁后显示裁切页。各裁切范围各自识别，异步结果不可覆盖其他选区。确认使用与分享导入相同的任务草稿映射和事务，失败复用同一任务 ID 和裁切范围重试。
- 截图画布只读当前空间下有附件且未删除的任务，包含已归档的完成记录。图片按任务 ID 关联，分组使用 createdAt，不跟随 dueAt。完成、恢复、删除复用原应用服务，编辑复用原详情。`ScreenshotCanvas` 只改变行列组合，行以首条任务 ID 标识，日期和翻页顺序沿用查询结果。重排时按任务 ID 重新定位，原任务移出当前分类时优先保留同排或邻排仍在的任务。
- 排版只需读取缩略图的尺寸元数据。画布按需异步加载可见图片，`ScreenshotEdge` 在后台取样缩略图四边，分别计算与浅色、深色背景的相似程度。`ScreenshotTileRegistry` 按任务 ID 在内存中复用宽高比和边缘结果，任务退出查询时清理。切换外观或提高对比度时只调整显示，不改原图和持久化模型。
- 待办、逾期面板与两个截图分类共用 `ScreenshotPeekLayer`。由 `ScreenshotPresenter` 以透明的 `.overFullScreen` 呈现 `ScreenshotBrowser`，保持原页面、底栏和导航栈，屏蔽底层操作。截图页由原导航栏显示加入时间和序号，`GalleryMascotHost` 保留同一小球。速览只读，速览与缩略图菜单均不导出截图。当前附件或画布任务消失、离开前台或应用上锁时关闭速览。
- `GalleryContent` 从同一次任务查询得出两类计数，仅为当前分类构建日期分组和翻页顺序。两类分别保留滚动位置，共用有容量限制的预览缓存。`ScreenshotThumbnailCache` 在待办、逾期和截图页之间按图片内容复用索引缩略图。待办和逾期列表各按前 24 行的任务顺序在后台准备缩略图，冷启动未命中时仍直接显示原缩略图。速览保留打开时的画布分组和顺序，原查询继续跟踪任务。翻页停稳后按当前任务 ID 更新收起目标，按需定位目标行。先展开当前图，再准备相邻页，最多保留当前及前后各一页。图片读取和解码在后台进行。
- `ScreenshotPage` 的同一张图片视图贯穿开合与阅读，投影复用可拉伸的透明图像。`ScreenshotViewerLayout` 在开合边界计算缩略图和阅读位置，交由 UIKit 与 Core Animation 插值裁切范围、位置、缩放和圆角。`ScreenshotPeekBackdrop` 将三档不同强度的实时系统模糊渐变衔接，近似连续变化的模糊半径。遮罩直接挂在各自的 `UIVisualEffectView` 上，按展开位置准备，翻页停稳或缩放结束时按需重新适配。开合期间不截屏、不逐帧重画遮罩或写入 SwiftUI 状态。滚动与捏合由原生滚动视图处理，关闭手势只直接更新容器变换与模糊范围。

### 3.4 工程卫生
- 若仓库启用了 `Localizable.xcstrings`，新增用户可见文案优先走字符串目录，不要把文案硬编码散落在页面中。
- 若仓库已安装 SwiftLint，提交前必须保证没有新增 warning 或 error。
- 若 Xcode MCP 可用，优先使用其构建、预览、问题列表、文档查询能力。

### 3.5 真机单 App 工作流
- Debug、Release 与 TestFlight 统一使用正式 `com.pigdog.Together` 身份，以及同一正式 Widget、URL Scheme、App Group、CloudKit 容器和 Associated Domains；不创建或引用 `.dev` App。
- 从 Xcode 真机运行 Development 构建会替换同一 Bundle ID 的 TestFlight / App Store 二进制，但保持同一应用与数据身份，适合在一个 App 中兼顾测试和日常使用。
- Development 签名仍可能受 PPQ 在线验证限制；无法完成验证时，唯一安装的 Together 可能暂时不可启动。当前明确接受该约束，不以双 App 隔离规避。

### 3.6 每日摘要调度
- 每日摘要只使用本机 `UNUserNotificationCenter`，不引入 APNs 服务端、第三方后端或 `BGTaskScheduler` 的准点承诺。09:00 早间摘要与 18:00 晚间总结使用两个稳定标识的每日 `UNCalendarNotificationTrigger`；旧版单一 18:00 标识必须在重排时清理。
- 统计口径复用任务 `appearsOnHome(for:includeOverdue:)` 语义：只统计当前个人空间中未归档、未完成、逾期或通知所属本地日期到期的任务；未来任务不计入。普通任务写入层保证计划日期存在，历史缺失日期在统计前归一化。零任务仍安排摘要，并使用明确零状态文案。
- 摘要内容在 App 启动、回到前台、任务变更、设置变更与 CloudKit 成功导入后重算；时区和自然日边界使用注入的 `Calendar`，禁止固定加减 24 小时。重复通知在 App 长期未运行时只能保留最近一次重算内容，这是 iOS 本地通知无法在触发瞬间读取 SwiftData 的平台边界，不得声称为服务端实时统计。
- `LocalReminderScheduler` 仅在权限、当前方式及提醒开关均匹配时调度一次测试。测试使用独立 UUID 和无任务动作的通知类别，Apple 闹钟只接受显式确认后的请求。关闭提醒、切换方式或取消测试时只清理对应测试，测试本身不建任务、不写履历或变更提醒方式。
- “任务提醒”关闭时同时取消任务提醒、早间摘要、晚间总结与旧摘要；“每日摘要”关闭后，后续任务写入不得重新安排摘要。通知权限只在用户主动开启相关功能时按需请求；拒绝后由 Profile 就地进入系统通知设置。

### 3.7 App Intents 边界
- `QuickCaptureTodoIntent` 在 `perform()` 内先请求标准本机实时活动，再由 `requestValue` 获取缺失标题。兼容动作 `CreateTodoIntent` 可接收外部标题，保存后再请求反馈。两个动作都使用主 App 进程的后台模式和本机解锁认证，复用 `TaskApplicationService.createTask`。后台与前台启动复用同一个 `AppContext`；只向已确认的个人空间写入，恢复中、应用锁开启或存储不可用时返回明确错误。成功后刷新今日 Widget，维持现有 SwiftData / CloudKit 链路。
- 反馈仅在保存成功后将同一实时活动更新为完成态。取消、错误与正常结束均按活动 ID 清理，同时运行的动作彼此不接管反馈。App 启动或再次请求反馈时清理本类残留活动。活动载荷不含任务标题或任务 ID；实时活动不可用时创建仍可完成。系统决定输入提示与实时活动的实际展示时机和尺寸。
- 应用内创建由 `AppRouter` 与独立 `TaskCreationView` 负责；`together://new-task` 仍作为前台深链，并复用同一创建页。快捷创建仅提供可组合的 App Intent 动作，不额外注册 App Shortcut、Siri 语句、Spotlight 索引或前台路由队列。
- Widget 完成与 Live Activity 完成仍保留各自的 `AppIntent`，并继续遵守统一应用层完成语义、最小共享事务、失败关闭和回到 App 的既有约束。
- 新的系统级任务动作及其写入范围按产品规格确认，真机验收覆盖操作按钮输入、冷启动、锁与失败反馈。

## 4. 架构原则
- 业务逻辑与 View 分离。
- 状态机不得直接散落在 View 中。
- 服务层先协议化，再实现具体服务。
- 数据模型、状态流转、页面路由必须清晰可追踪。
- 新增模型应优先面向 `Task / TaskList / Project / Reminder / UserProfile` 抽象。
- 当前代码里旧的 `PairSpace / relationshipID / Invite / TaskMessage / Premium / Supabase` 命名属于待删除历史包袱；新开发不得继续扩散这些语义。

## 5. 数据策略
- 产品层只暴露单人任务空间，不再强调或预留复杂 Space 概念。
- 技术层目标是干净的单人 SwiftData schema。
- CloudKit private database 是唯一跨设备同步与恢复能力。
- Supabase 只作为旧代码删除对象，不再作为 canonical backend、恢复源、推送触发、头像存储或同步通道。
- RevenueCat / Paywall / PremiumGate 只作为旧代码删除对象，不再作为功能门禁。

### 5.1 待办履历数据架构

- 采用 `docs/adr/0024-append-only-task-lifecycle-events.md`：现有 `PersistentItem` 继续是任务当前状态的唯一真相；新增独立、追加式的 `PersistentTaskLifecycleEvent` 保存计划语义事实。推迟次数、累计推迟时长、恢复次数和趋势均由事件派生，不在任务记录上维护可竞争累加的权威计数器。
- 事件模型只使用 CloudKit 兼容的标量字段，不依赖 required relationship、`.unique` 或数据库级 cascade。建议字段为：稳定 `id`、`taskID`、`spaceID`、`kindRawValue`、`occurredAt`、前后 `dueAt`、前后 `hasExplicitTime`、可选未完成子任务数量以及 schema version；不保存 UI 入口、按钮来源或展示文案。
- 事件类型为 `created / firstScheduled / postponed / movedEarlier / completed / reopened`；`scheduleCleared / rescheduled` 仅为历史记录解码兼容，不再由当前普通任务写入路径产生。未知 raw value 必须安全忽略并保留记录，不能导致整个任务无法读取。
- `PersistentItem.dueAt` 为兼容既有 SwiftData + CloudKit schema 继续保持 optional，但普通任务的创建、更新和改期应用服务必须将 `nil` 归一化为操作日本地零点，并同时清除时间精度和提醒。启动身份恢复及 CloudKit 导入后的仓储迁移只更新 `dueAt == nil` 的未完成普通任务；已完成旧记录不得回填，以免改写历史复盘口径。迁移必须幂等、逐空间执行、参与 CloudKit upsert，且不得经过普通 `saveItem` 生命周期分类器或补写事件。
- 逾期批量迁移逐任务调用既有应用服务；每项日期、提醒、生命周期事件与本地保存保持单项原子。批量允许部分成功，不建立跨任务数据库事务或新的批量事件类型。原提醒不存在则保持不存在；按原提醒提前量重算后仍在未来才保留，否则清除。
- 新任务成功创建时，在一个 `ModelContext` 保存中同时写入任务与 `created`；若创建时已有日期，同时写入 `firstScheduled`。创建失败时两者均不得落库。
- 后续编辑先比较已持久化的 before / after 快照，再生成至多一条净排期事件；提醒变化、标题变化、同一语义值重复保存和保存前撤回均不产生事件。任务状态没有实际变化时，完成或恢复请求必须幂等，不追加事件。
- 普通待办的完成、恢复、排期变化与对应事件必须在同一个本地数据库事务中提交；任一写入失败则整体回滚。应用服务负责权限、提醒和同步协调，repository 负责当前任务与事件的原子持久化，View / ViewModel 不自行分类事件。
- Widget 的 `AppIntent` 继续遵守最小共享 SQLite transaction 路线，禁止用局部 SwiftData schema 打开主库。事务必须在更新 `ZPERSISTENTITEM` 的同时插入完成事件并更新现有 sync outbox；若事件表或必需列尚不可用，必须失败关闭并深链回 App，不能产生“任务已完成但履历缺失”的部分成功。
- App 内、通知与 Live Activity 的完成操作必须复用同一应用服务 / repository 语义。Widget 虽使用低层 SQLite 写入，也必须复用同一状态转换条件、事件字段和幂等规则；入口来源不进入数据模型。
- 多设备合并后先按事件 `id` 去重，再按 `occurredAt + id` 稳定排序并通过任务生命周期状态机重放；没有中间恢复的重复完成、没有中间完成的重复恢复等无效重复不计入指标。当前任务记录仍决定最终当前状态与当前 `completedAt`，派生缓存随时可从当前任务与有效事件重建。
- `TaskDataExporter` 从完整主库新建只读用途的 ModelContext，在独立 actor 上按空间和任务 ID 分批获取已保存记录、子任务、旧周期完成与履历，按白名单生成带版本号、导出时刻和时区的 JSON。日期使用带毫秒的 ISO 8601。排除删除标记、草稿、图片和用户身份。记录解码失败终止导出，切换空间或锁定时丢弃未交付文件。系统文件导出面板只在用户确认后打开。
- 归档只更新任务当前状态，不删除事件；永久删除必须在同一 repository 操作中显式删除该 `taskID` 的全部事件，再删除任务。恢复、备份、CloudKit schema probe 和数据导出链路必须包含事件模型。
- 写路径应扩展现有 `ItemRepositoryProtocol` 的原子 mutation 能力，而不是让一个独立 event repository 在任务保存后补写。读路径可独立为 `TaskLifecycleReviewRepository`，向 ViewModel 返回 `TaskLifecycleSummary / TaskLifecycleTimeline / ExecutionReviewSnapshot` 等不可变投影；ViewModel 不直接查询 `PersistentTaskLifecycleEvent`。
- 事件存储至少按 `taskID` 与 `occurredAt` 支持高效检索；执行回顾先筛出当前周期及上一周期同期的候选任务，再批量读取这些任务的事件，禁止页面打开时 hydration 全库全部事件。若后续增加摘要缓存，必须带计算版本并可删除重建。

### 5.2 迁移与历史完整性

- 在现有 versioned schema 后追加新版本；已发布的旧 schema 保持不可变，只做 additive lightweight migration，不修改旧 model 定义。
- 升级前任务不得伪造历史事件。存在与正式创建时间一致的 `created` 事件才代表完整受管生命周期；否则 UI 将已知 `createdAt / completedAt` 与升级后事件结合展示，并明确标记“更新前未记录”。
- 旧任务在升级后第一次真实变化时只记录该次变化，不反推首次计划、推迟或恢复。缺少 `created` 事件时，即使升级后第一次设置日期可写入 `firstScheduled` 作为“更新后首次记录的计划”，该任务仍属于不完整生命周期，不得把该值冒充全生命周期首次计划，也不得进入首次计划兑现率；不能把升级时已有的当前截止时间擅自反推为历史首次计划。
- 发布前必须在开发环境初始化新增 CloudKit record type / fields，并按现有发布流程部署到 production；本地迁移成功不代表 CloudKit production schema 已可用。

### 5.3 指标计算规则

- `TaskLifecycleEventClassifier` 作为纯领域逻辑接收 before / after schedule，当前写入输出首次计划、推迟、提前调整或 no-op；取消排期 / 重新计划分支仅保留旧数据兼容测试，SwiftUI 不参与日期分类。
- 日期型计划使用用户当前本地 `Calendar` 的自然日边界比较；具体时间计划使用绝对时刻比较。跨夏令时、跨时区、月末、年末与周一计算必须使用 `Calendar`，禁止用固定 `24h` 秒数代替自然日。
- “推迟到明天”和“推迟到下周一”都从操作时本地日期计算目标自然日；若原任务有具体时刻则移植其本地时分，并保持提醒相对截止时间的提前量。逾期任务不能在快捷推迟后仍因沿用旧日期而逾期。
- 单任务统计以有效事件重放结果计算；最终完成时间以当前完成状态和当前 `completedAt` 为准，首次完成取第一条有效完成事件，完成耗时从正式创建时间起算。恢复后未再次完成的任务没有最终完成耗时。
- 缺少完整 `created` 事件的旧任务仍可使用可信的 `createdAt + 当前 completedAt` 计算最终完成耗时，并可使用完成时已知的最后计划计算最终计划按时；推迟 / 恢复只显示“更新后记录值 + 更新前未记录”，首次计划兑现率始终排除。
- 周 / 月执行回顾按最终完成时间筛选当前仍完成的普通待办，当前周期截取至参考时刻；上一周期使用相同本地日历进度。参考时刻可包含，自然周期终点必须排除，避免较短上月把下月零点计入。完成总数由快照 completedItems 数量导出，明细复用同一集合并按 completedAt 倒序、UUID 稳定排序。首次安排与向后调整比较保留双方数量及分母，各指标双方均至少五项有效样本才显示。
- 执行回顾不计算创建至完成耗时、最终计划按时率、无计划完成可见指标或当前未完成风险。值得回看仍按重新打开、多次向后调整、晚于首次安排完成唯一归因，但选择时先覆盖不同原因，再用剩余候选补至最多三项。文案转换复用 TaskLifecycleFormatting，样本不足不能被解释为失败或零次变化。

## 6. 工程组织建议
- `App/`：App 入口、路由、会话、依赖容器
- `Domain/`：实体、枚举、协议、状态机
- `Services/`：repository、本地存储、CloudKit 状态、通知、OCR
- `Features/`：Today、Lists、Projects、Calendar、Profile、截图待办
- `Shared/`：设计 token、基础组件、动画工具
- `PreviewContent/`：mock data、preview fixture

## 7. 默认开发顺序
1. 文档与边界统一
2. 移除 Supabase / RevenueCat / 双人协作骨架
3. Task / List / Project / Reminder 模型与状态机
4. 服务协议与 SwiftData / CloudKit 持久化
5. Today 首页主链路
6. 清单与项目
7. 时间与提醒能力
8. 创建入口、详情页、搜索筛选
9. 设置、提醒与截图待办
10. Widget 适配与最终验收

## 8. AI 执行规范
- 复杂任务先给：目标、影响范围、方案、风险。
- 未读文档不要直接写页面。
- 优先更新现有文件；仅在缺失关键文档时新增文件。
- 每次改动先保证可运行，再做精修。
- 所有不确定处必须显式标记为 `Open Questions`。

## 9. 测试与验证
- 状态机逻辑必须可单测。
- 数据模型转换与 repository 行为必须可单测。
- 关键 ViewModel 行为必须可单测。
- 首页 / 例行任务 / 项目关键页面必须有 Preview + mock data。
- 只要涉及动效状态切换，就至少做一次真机构建或 Preview 回归。
- 只要新增或重构自定义动画，就必须验证状态切换、阶段衔接、Reduce Motion 降级和连续触发下无明显掉帧。
- 动态 Metal 背景发布前必须在支持 120Hz 的真机以 Instruments 验证待办静置、长列表滚动、待办 / 定期快速切换、详情 / 创建反复开合、前后台、低电量及热状态降级；记录 Core Animation 帧时间、GPU/CPU 使用与 Energy Log。泛型构建或模拟器结果只证明编译，不代表帧率、温度或续航验收通过。
- 待办履历必须覆盖：所有排期转换矩阵、创建 / 完成 / 恢复幂等、累计推迟与最终偏差、日期型按时边界、DST / 时区 / 周五到周一、旧数据不完整标记、归档保留、永久删除清理及事件重放去重。
- repository 测试必须注入事件写入失败，证明任务当前状态与事件同事务回滚；Widget SQLite 测试必须验证成功事务、schema 缺失时失败关闭、重复点击幂等以及 sync outbox 一致。
- 集成验证必须逐条覆盖 App、通知 action、Widget AppIntent、Live Activity AppIntent 的完成路径，并验证 App 前台、Widget snapshot、CloudKit 导入后的当前状态和履历一致。
- UI 测试或真机验收必须覆盖内联最近三条 / 展开全部、旧数据说明、已完成回顾、执行回顾周 / 月切换、同期趋势、少样本隐藏趋势、空态、Dynamic Type 换行、VoiceOver 顺序、Reduce Motion 与深浅色。

## 10. 禁止事项
- 禁止继续把绑定流、邀请流、双人决策流当首版主目标。
- 禁止把当前产品重新做成情侣运营或关系运营工具。
- 禁止把多人模式提前做成当前功能。
- 禁止继续新增 Supabase / RevenueCat / Paywall / PremiumGate 依赖。
- 禁止把 OCR 识别结果未经用户确认直接写入任务或项目。
- 禁止为了快速交付把核心状态写死在 View 层。
- 禁止无理由引入大型第三方状态管理或动画库。
