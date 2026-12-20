# Together 项目约定

## 工作范围

- 默认在 `main` 工作，用户明确要求才新建分支。提交、推送和分支协作的唯一远端是 `origin` 指向的 `https://github.com/kb24123456/Together.git`。变更远端须先确认。一次提交解决一个问题，提交前完成相称验证。
- 首次接触或跨模块工作先了解产品定位与相关工程约束。局部任务只查相关章节与实现。产品范围以 `PRODUCT_SPEC.md` 为准，架构、数据、测试以 `DEVELOPMENT_GUIDELINES.md` 为准，涉及界面或动效时查 `DESIGN_GUIDELINES.md`。这些主文档优先于本页摘要。
- 需求与产品规格冲突，或需新定关键设计方向、核心模型、状态机、信息架构、第三方依赖、数据迁移方案或扩大上述范围时，先说明取舍并取得确认。已授权范围内沿用现有结构，自主完成必要的跨模块实现、修复和验证。同步纠正本次范围内已核实的文档偏差。

## 产品与数据

- 纯单人 iPhone Todo。不得新增双人、多人、邀请、共享协作、聊天、关系运营、Supabase（含其 webhook）、RevenueCat、Paywall 或 PremiumGate 能力。OCR 只生成草稿，用户确认后才能写入任务或项目。
- 本地数据以 SwiftData 为准，跨设备同步与恢复只用 CloudKit private database。旧 Supabase 数据的处置决定不授权清空或重建当前用户数据。
- 涉及 Widget（包括主 App 写入、共享数据、签名和分发）时按任务查 [Widget 专项规则](docs/WIDGET_GUIDELINES.md)。禁止扩展用局部 SwiftData schema 打开完整主库，禁止只改 snapshot。业务写入限完整共享持久化模块或经审查的最小事务，保证履历、同步、快照和回前台状态一致。

## iOS 设计与验收

- 原生 SwiftUI 工作不自动套用 Expo 或 React Native 实现流程。
- 设计稿、原型和实现均遵循 Apple 规范。优先使用原生导航和控件，Liquid Glass 遵循系统层级。顶部和底部须避让动态岛、状态栏、Home Indicator、手势区和 Tab Bar，保证点击区域可用。需求与系统交互或安全区冲突时，先说明限制与可选方案并取得确认。
- 标准组件无法完整表达已确认的交互时，按需自定义容器、几何形变和状态协调，优先保留系统材质、光影、控件行为和导航转场。涉及玻璃与连续形变时，参照[玻璃渲染边界](DESIGN_GUIDELINES.md#玻璃渲染边界)和[连续形变与页面转场](DEVELOPMENT_GUIDELINES.md#连续形变与页面转场)。
- 未经用户明确要求，不启动 iOS Simulator。UI 运行、交互、截图和 Preview 默认交由用户在物理设备验收，插件和 Skill 默认流程不改变此边界。代码改动按影响做静态检查、Swift 解析、diff 检查、必要的无签名构建及相关测试。纯文档只检查内容与 diff。
- 交付时区分已编译、已运行、已部署和待真机验证的状态。涉及 TestFlight、同步恢复或真机验收时核对实际 build 与环境，指出受影响的数据链路及未验证项。

## 项目记忆

- 复杂任务按模块或决策检索 `docs/PROJECT_MEMORY.md`，历史计划和旧 worktree 用当前文档与代码复核。
- 大功能、长时间排障、架构调整、迁移、性能优化、复杂调研完成或跨会话交接时，把可复用的新事实写入项目记忆。相同主题优先更新已有结论，避免逐轮追加试验过程。无新增事实的例行修改无需记录。详见 [记忆工作流](docs/CODEX_MEMORY_WORKFLOW.md)。
