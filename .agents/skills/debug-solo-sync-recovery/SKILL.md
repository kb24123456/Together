---
name: debug-solo-sync-recovery
description: Diagnose missing Together data after device changes, updates or reinstalls, and SwiftData or CloudKit sync failures. Skip ordinary UI edits.
---

# Together 单人数据恢复排障

先确认故障发生在原设备、升级后、重装后还是另一台设备。核对实际 build、安装来源、iCloud 账号是否一致、容器和环境，使用最少的脱敏记录标识比较前后状态。不要据空列表推断数据丢失。

## 按证据定位

- **本地读写**。查 `Together/Persistence/PersistenceController.swift` 中的 `persistentStoreURL`、App Group 路径与回退路径、schema、迁移和启动探测结果。区分库打不开、目标行缺失、记录存在但未显示。保留原库及关联文件，不自动重置或重建。只在授权范围内检查设备数据。
- **云端同步**。正常持久化使用 CloudKit private database，Demo 和内存配置不证明生产同步。对照 `Together/Sync/CloudKitSyncConfiguration.swift` 与实际签名，区分本地保存、源端导出、目标端导入和错误。不要用本地 outbox 或单次事件成功推断某条记录已跨设备恢复。
- **导入后显示**。检查 `Together/App/AppContext.swift` 中的首次导入等待、个人身份解析、当前空间与导入后刷新。头像问题另查资料恢复和资源到达时间，任务问题核对查询、日期和完成状态过滤。
- **Widget 写入**。仅相关时按 `docs/WIDGET_GUIDELINES.md` 核对共享库、最小事务、履历、outbox、快照与回前台刷新。

## 验证

按故障层选择能复现问题的测试。身份和资料场景可从 `TogetherTests/TogetherTests.swift` 的个人空间合并与延迟头像导入用例入手。涉及恢复路径的改动须用包含修复的 build 验证实际恢复，注明尚未证实的环节。分发、删除重装和真实数据操作须先核实授权与数据保护条件。遵循项目设备边界。
