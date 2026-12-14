# Together Widget 开发与验收

适用于主 App、扩展、共享存储及签名分发中的 Widget 相关工作。设备与授权边界沿用根目录 `AGENTS.md`。

## 共享存储与业务写入

- 新增 Widget、改变共享存储或签名配置、准备分发，或排查能力故障时，核实 App Group、主 App entitlement、Widget entitlement、Apple Developer 后台能力和 provisioning profile 一致；纯展示修改不重复完整后台核验。当前共享组为 `group.com.pigdog.together.shared`。
- Widget extension 禁止用局部 `@Model` / 局部 SwiftData schema 打开主 App 的完整 SwiftData store。原因是 extension schema 不完整时可能污染或触发主 App store 打开失败，进而造成任务、项目、例行事务等数据风险。
- Widget 需要改动任务状态时，只允许采用以下两类路径之一：
  1. 主 App 提供完整、共享、安全的持久化模块；
  2. Widget 只做经过审查的最小共享写入，当前路径见 `TogetherWidget/TodayTaskCompletionIntent.swift`。任务状态或 occurrence completion、适用的完成履历与 sync outbox 应在同一 SQLite 事务内写入。按 `DEVELOPMENT_GUIDELINES.md` 的履历规则处理幂等与缺表失败，禁止部分成功。
- Widget 的 AppIntent 不能只更新 widget snapshot；凡是“完成任务、恢复任务、删除任务、修改状态”等业务动作，必须同时保证主 App 数据源、CloudKit 同步链路、widget snapshot 和回前台 reload 链路一致。
- Widget snapshot 只能作为展示缓存和动画状态，不是业务真相。业务真相必须回到主 App SwiftData 数据库。

## 展示与交互

- Widget 完成动画必须状态驱动：先保留被点任务展示虚线框填充和勾选，再让整行消失，最后让补位任务执行出现动画；不要让勾选图标单独消失，也不要在最后一项完成时直接跳空态。
- Widget 空态、插画、字号、颜色和文案应优先复用 Today 当前设计语言；如果 Today 使用 `EmptyCalendar` 小猫占位图，widget 不应误用 `EmptyList` 等其他插画。
- 小号 widget 中，只有虚线完成框可触发完成动作；其他区域应进入 App。实现时要明确 Button / widgetURL 的命中边界，避免整行误触完成或完成框无法触发。

## 同步、真机与分发

- Widget 与 App 同步问题必须同时测三条链路：
  1. App 修改任务后 widget 是否刷新；
  2. Widget 完成任务后 App 前台列表与下拉刷新结果是否一致；
  3. App 恢复已完成任务后 widget 是否重新出现对应待办。
- 如果 widget 或恢复链路导致本地 store 重建、schema/probe 失败、数据缺失，排查时必须检查 SwiftData store、CloudKit private database 状态、App Group store 路径和 Widget SQLite 最小写入逻辑。
- 真机验证 widget UI / provider 改动时，不能在同一 `CFBundleVersion` 下反复安装后直接判断桌面结果。WidgetKit / SpringBoard 可能复用旧 timeline 渲染缓存，添加页 preview 已更新也不代表桌面 widget 已更新。每次改 widget extension 后应提升主 App 与 extension 的 `CURRENT_PROJECT_VERSION`，或删除重加 widget / 重启后再验收。
- Widget extension 的 `Info.plist` 必须包含 App Store Connect 要求的基础 bundle 字段，尤其是 `CFBundleDisplayName`。本地 archive 成功不代表 ASC 上传会通过；上传 TestFlight 前应检查归档内 `TogetherWidget.appex/Info.plist`。
- Widget snapshot 里禁止直接塞未处理的原始头像、相册大图或其他大尺寸图片 Data。主 App 写入前必须生成 widget 专用缩略图，并控制单个 snapshot 总字节量；小号 widget 要有旧 snapshot 大图 Data 的降级兜底，否则可能在桌面宿主快照归档时整块空白。
- Widget 问题依据证据选择数据层、timeline/provider、受影响 family 渲染树或 SpringBoard 缓存入口；原因不清时逐层证伪。中号/大号正常不能证明小号正常；添加页 preview 正常也不能证明桌面 widget 正常。
- Widget 文本中的纯数字如果不希望出现本地化千分位分隔符，必须使用 `Text(verbatim:)` 或提前生成非本地化展示字符串，不要使用 `Text("\(number)")` 这类 SwiftUI 本地化插值。
- 所有 widget 视觉色值必须显式适配 `colorScheme`。背景、强调色、分割线、空态插画、头像占位、头像描边、阴影和完成框都不能只按浅色模式硬编码；新增 widget 前优先复用已有 widget theme。

## 验证范围

- Widget 验证按受影响行为选择，并始终明确未完成的真机部分：
  - 纯展示变化：`git diff --check`、受影响目标编译及相关 snapshot/展示检查；真机检查受影响 family、内容长度、深浅色和交互。不默认运行同步、删除重装恢复或完整签名核验。
  - 业务写入、共享 schema、sync outbox、同步或恢复变化：运行相关 snapshot 与 CloudKit/SwiftData 数据一致性测试、`xcodebuild build-for-testing`，并覆盖本页列出的三条 App ↔ Widget 真机链路；恢复路径变化必须验证删除重装恢复，操作真实数据前核对授权和数据保护条件。
  - entitlement、签名或分发变化：检查当前归档、App Group 能力、后台配置和对应分发链路。桌面点击、动画和回前台行为在改动影响这些路径时验收。
