# 2.0 隐私声明核对

当前源码判断：不追踪，开发者及集成 SDK 不收集应用内用户数据。此结论适用于 2.0 候选，不等同于已更新 ASC 线上隐私标签，也不能代表旧版行为。

## 证据

- `Together/Persistence/PersistenceController.swift`：正式数据使用 `cloudKitDatabase: .private(...)`；内存容器不使用 CloudKit。
- 当前锁定依赖只有 TogetherCore 1.1.0 与 RiveRuntime 6.25.1；Rive 的 PrivacyInfo.xcprivacy 收集数组为空，声明 SystemBootTime `35F9.1`。
- `MascotRuntime.swift` 从 Bundle 读取本地 Rive 资源；OCR 用 Apple Vision 在设备处理，草稿经用户确认才入库。
- 当前源码无 Supabase、RevenueCat、第三方广告/分析上传。遗留 `AvatarStorageUploader.downloadAvatar` 仅定义、没有运行时调用；本次不作无关死代码清理。
- 邮件反馈由用户在邮件应用中主动发送，明确发件人和内容，邮箱与附件可能被开发者收到；此渠道已在政策中披露，不能宣称开发者在任何场景都不收到信息。
- `Together/PrivacyInfo.xcprivacy` 移除旧第三方账号方案遗留的姓名、用户 ID、邮箱、照片及内容收集声明；保留本地 UserDefaults `CA92.1` 和 SystemBootTime `35F9.1`，补充共享 App Group UserDefaults `1C8F.1`。
- `TogetherWidget/PrivacyInfo.xcprivacy` 补齐同一 App Group UserDefaults `1C8F.1`，不新增数据处理。

上述是基于当前源码、依赖清单和归档清单的判断，未运行设备网络追踪。隐私权限不等于开发者收集；Apple 对“收集”的定义要求传出设备并可由开发者或第三方在实时请求外取得数据。

## ASC 操作边界

API key 无法直接读取/发布 App Privacy。本轮 `asc web auth status` 初始为未登录；用户需在终端完成 `~/.local/bin/asc-5.3.4 web auth login --apple-id <Apple Account email>`，密码和双重认证码不写入仓库或聊天。

登录后先 pull 线上声明，保留备份，再按候选实际行为生成 plan、apply 和回读。隐私标签发布影响线上页面，应结合旧版仍在售及其实际后台处理情况决定公布时点，不把候选源码声明自动等同于所有已发行版本。

## 官方来源

- [Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)：收集定义、第三方依赖与自愿支持反馈披露条件。
- [CloudKit private database](https://developer.apple.com/documentation/cloudkit/ckcontainer/privateclouddatabase)：私人数据库数据不在开发者后台可见。
- [Required reason APIs](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)：共享 App Group UserDefaults 使用 `1C8F.1`。

## Retrieval Evidence

Query: `App Store distribution archive CloudKit production schema provisioning profile Widget extension entitlements release`

命中 keys：无。实际采用记录：无。结果：无需 Expert Delta。签名核对应用 axiom-security，隐私声明应用 axiom-integration。

网页登录诊断：4.11.0 命中已停用的 Olympus 配置接口 404；5.3.4 包含官方 PR [2483](https://github.com/rorkai/App-Store-Connect-CLI/pull/2483) 与 [2570](https://github.com/rorkai/App-Store-Connect-CLI/pull/2570) 的修复。安装独立命令 asc-5.3.4，原 asc 4.11.0 保留用于本轮已验证 API 流程。

本轮最终状态：用户使用 5.3.4 登录成功；线上旧版 13 项声明已备份，`privacy-2.0.json` 通过只读 plan（1 add / 13 deletes）。未 apply 或 publish，以避免在 1.0 仍在售时提前改变线上标签。协议已回读 pending=false。
