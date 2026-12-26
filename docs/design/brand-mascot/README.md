# Together 品牌小球

## 现行实现

2026-12-22 起，App 中的品牌小球使用 Swift、MetalKit 和原生路径动画，主工程已移除 Rive 运行库与随包动画文件。保留纯色正圆与球面眼神，书写使用灰色笔且没有笔迹。导航交接继续由同一角色完成。

- [运行代码](../../../Together/Features/BrandMascot/)与[离屏验证、静态素材生成和真机检查](2026-12-22-flat-metal/Production/README.md)是当前维护入口。
- [C2 扁平动效试演](2026-12-22-flat-metal/README.md)记录日常表情来源。[C3 小小奇遇](2026-12-22-flat-metal/Theatre/README.md)记录八个故事、分屏特别篇和触摸表演。App 中可从「设置 → 关于一二 → 小球剧场」进入，也可触摸首页小球后在 4 秒内点标题进入。静态模式点小球直接进入。
- 三个主页支持 12 种分层待机动作、轻点、双击、长按松手和揉动。[《雨停以后》与每日回礼](../../../Together/Features/BrandMascot/MascotStory.swift)只在今天的待办页自然出现。四幕进度和回礼时间独立，仅在本机完播后记录。剧场选播不改书签。
- 用户对旧版本及试演的反馈是设计依据。新实现尚待真机验收。

## 历史设计与验收

2026-09-15补充：用户确认眼距缩短约14%、眼线加粗25%，[眼部精修版](2026-09-15-diligent-writing/eye-refinement-review/README.md)已导出接入，并完成Build57签名构建、实体iPhone17覆盖安装与启动；实际眼型和输入体验待用户验收。

2026-09-15：书写形象按用户选定的「专注苦写」方案更新：集中眼神、缩小错位圆手、清晰灰色长笔杆、无底部笔迹，3.6秒内三组有轻重的短笔画配合轻微下压。只改四条生产书写时间轴及一个配色默认值；实际资源、浅深色降级图、原生回放、构建及待真机验收见[本轮记录](2026-09-15-diligent-writing/README.md)。

2026-09-12：当前代码修复首页进入编辑时直接跳动：入场离开 SwiftUI 暂时关闭 UIKit 动画的布局事务后启动，保留同一真实渲染视图、原生落点和返回协调方式；移动途中自然拿笔，不再等待停靠。Mac Catalyst 隔离复现已记录修复前无中间位置、修复后连续中间位置，用户随后确认连续多次切页的 iPhone 真机复测保持正常；[复测记录](2026-09-12-repeat-switch-diagnostics/README.md)保留此前暂停现象及未确认的根因。此前 V1 造型、书写幅度及完整使用流程的验收不代表新版已验收。

当时的入口为[入场直跳修复](2026-09-12-entrance-start/README.md)。历史阶段：[入场与抵达后书写](2026-09-12-editor-arrival/README.md)；[可见跨页承接](2026-09-10-visible-transfer/README.md)；资源制作：[连续性与改期提示](2026-09-10-continuity/README.md)。

### 历史 Rive 归档

- 可交付 `.riv`：[下载](2026-09-15-diligent-writing/eye-refinement-review/deliverables/together_sphere_motion_study.riv)
- 完整可编辑 `.rev`：[下载](2026-09-15-diligent-writing/eye-refinement-review/deliverables/together_sphere_motion_study.rev)
- 最后一次修改前完整备份：[before.rev](2026-09-15-diligent-writing/backups/before.rev)
- 历史运行资源 SHA256 为 `731a86cd92f84705790c71960b4dc0d0b82e9a73e7b3ab67cd2017b697c9c0db`，4269185 bytes。
- [Rive原项目](https://editor.rive.app/file/together-sphere-motion-study/2564580)：`TogetherSphere` / `Mascot` / `TogetherSphereModel`。

当时的运行接口、表情和资产验收见[眼部精修版](2026-09-15-diligent-writing/eye-refinement-review/README.md)和[连续性与改期提示](2026-09-10-continuity/README.md)。旧文件保留作设计参考，不在主程序加载。

### V1 验收基线与后续

- 用户确认：此前 V1 真机视觉及完整使用流程无问题，新版不沿用该确认。验收来源为用户报告，未将未逐项说明的项目扩写为独立测试结果。
- 已有工程证据：[A4接入](2026-09-10-writing-a4-integration/README.md)、[幅度增强](2026-09-10-writing-amplitude/README.md)；签名构建、资源一致性、原生回放和静帧检查已通过，当时的 V1 已安装并启动，本轮新版尚未安装。
- V1 归档当时只更新文档和资源清单。本轮实现、构建与未完成的真机验收记录见上方连续性入口。
- 用户于2026-09-10明确取消性能与能耗专项检查，认可当前体验。准备阶段安装了相同V1资源的Release构建；首轮采样连接超时，没有取得有效测量数据，未做性能优化。后续不继续采样，也不将取消记为测量通过。
- 设计阶段收敛，后续只针对实际缺陷或新业务需求调整，不继续无目标微调。未创建Git提交、标签或推送。

制作流程已多次复用，后续若继续扩展，可将“完整备份→限定修改→原生小尺寸回放→资源一致性→真机安装”整理成专用Rive Skill；本次不新增工具或流程文件。
