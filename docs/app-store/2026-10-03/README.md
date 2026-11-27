# 一二 / OneTwo 2.0（61）正式提审记录

## 2026-10-08 正式发布

用户明确授权“立刻执行发布”。ASC CLI 5.3.4 对 version `25a0d05b-80ef-4a58-bbed-b210ddf5b3e0` 执行 `versions release --confirm` 成功；独立回读从 `PENDING_DEVELOPER_RELEASE` 变为 `READY_FOR_DISTRIBUTION`，关联正式 build `368315e9-dbea-49f0-97cc-10230fe5d3b8`（61）。未重新构建、替换候选或修改销售地区。

此前 2026-10-04 因找不到三个旧内购入口被 2.1(b) 拒绝；同日 00:41 北京时间已回复，明确新版移除购买功能，请 Apple 排除旧商品审核。用户收到 2026-10-05 的审核通过邮件；10 月 8 日 API 证实等待手动发布，已执行上述发布。本次没有修改三个旧商品状态。

发布后首次中国区、美国区 Apple Lookup 公共查询仍为 1.0，属于当前传播结果；不能据后台 READY_FOR_DISTRIBUTION 声称所有商店页面已更新。Apple 官方说明手动发布后最多可能需 24 小时出现在 App Store。

**2.0 隐私标签切换已完成。** 用户恢复 ASC 网页登录后，已 pull 备份旧 13 项声明，plan 确认 1 add / 13 deletes；ASC 原始版本列表同时确认 2.0 为 `READY_FOR_SALE` / `READY_FOR_DISTRIBUTION`、`downloadable=true`。按既定发布计划 apply 并调用 publish；独立 pull 只剩 `DATA_NOT_COLLECTED`，与 `docs/app-store/2026-09-18/privacy-2.0.json` 完全一致，`published=true` 且 known=true。apply 可能已更新 published metadata，故 publish 回执 changed=false / wasPublished=true；不把 changed=false 误判为未发布。公开页面和 Lookup 最后读取仍为旧内容，未证实各地区页面与标签传播完成，也不声称二进制和标签原子切换。候选真机功能及同步恢复验收仍未记录完成。

证据位于忽略目录 `build/app-store-2026-10-08/release/`：version-before.json、release-receipt.json、version-after.json、storefront-cn.json、storefront-us.json、verification.json，及 privacy-before.json、privacy-plan.json、privacy-apply.json、privacy-publish.json、privacy-after.json、privacy-after-receipt.json。此前回信证据在 `build/app-store-2026-10-04/rejection/`。本轮执行版本发布、隐私标签切换和独立核验，未提交或推送 Git。

官方参考：[手动发布版本](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option/)、[隐私回答对应当前在售版本](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)。

## 最新候选 2.0（61）

**已正式提交 App Review。** 用户确认 ICP 提供商关系与 App 权属并授权后，网页执行确认，名称不匹配警告消失。重试 CLI 提审成功；北京时间 2026-10-03 23:46:32，submission ID `fe1f4095-dba7-407f-b568-637aaea0e3ee`。API 独立回读版本与 submission 均 `WAITING_FOR_REVIEW`，包含 1 个审核条目、关联 build 61；网页同样显示 iOS 2.0 / 1 个项目 / 等待审核。`releaseType=MANUAL`，未公开上线、未发布 2.0 隐私标签。证据 `submission-after-icp.json`、`submission-final.json`、`submission-final-items.json`、`version-final.json`、`versions-final.json`、`app-review-submitted.png`、`icp-confirmed.png`。新候选真机行为与运行单元测试仍未完成，用户明确要求正式提审，本次并未将其记为已验收。

用户授权重新构建上传并正式提审。当前批量删除代码已以正式 App/Widget 61 签名 archive/export，演示版保持 59。IPA 严格签名、正式身份、有效 App Store profile、Production CloudKit/APNs、共享组与隐私清单检查通过，255 个源文件指纹一致；Release 无新增警告文本。Apple 处理 VALID / APP_STORE_ELIGIBLE，build ID `368315e9-dbea-49f0-97cc-10230fe5d3b8`，已替换 2.0 关联构建，测试说明中英文回读一致；审核说明补充批量删除入口。新候选真机与单元测试未实际运行，不以此前 build 60 安装代替。

首次提审尝试曾被 Apple ICP 校验阻止：`Your developer name does not match MIIT's records`，关联 `/v1/appIcpNumberDetails/6763774768`。该次失败后版本为 PREPARE_FOR_SUBMISSION / MANUAL、reviewState NOT_SUBMITTED；CLI 保留空草稿 submission `45346d23-b700-461a-a45d-124adf57b6a5`（READY_FOR_REVIEW，0 items），并非已进入审核。最终 deep validation 虽 0 errors/2 warnings/0 blocking、5 passed，未覆盖此 ICP 阻塞。

网页独立确认该错误并打开“确认 ICP 备案号信息”：需账户持有人确认提供商与备案主体/附属关系及 App 所有权。用户随后明确确认声明真实并授权，已点击确认并完成提审；未更改姓名或备案号。证据在 `build/app-store-2026-10-03/candidate-61/`：artifact-verification.json、source-provenance.json、build-info.json、validation-appstore.json、submission-preserved.json、submission-items.json、icp-confirmation-required.png。未公开发布，旧隐私标签保留。

2026-10-03：最新源码已完成签名归档、导出与 ASC 上传，Apple 处理结果为 `VALID`，已替换 2.0 草稿原先关联的 build 58。内部 TestFlight 为 `IN_BETA_TESTING`；版本仍为 `PREPARE_FOR_SUBMISSION`，发布方式 `MANUAL`。尚未提交 App Review，也未公开发布。

后续代码变化：用户真机发现旧逾期任务后要求批量删除，当前工作区已加入首页/逾期 Sheet 批量删除并完成无签名 build-for-testing，尚未上传新候选。**build 60 不包含批量删除，当前工作区已不再与其源码指纹一致；下次发布须重新归档、提升正式 App/Widget build 号并上传，不复用 build 60 验收新功能。** 生产 schema 部署结果继续有效，无需为本次 UI/批量服务调用部署新 schema。

商店元数据与已批准的中英文各 6 张截图沿用 [9 月发布记录](../2026-09-18/README.md) 和 [截图回执说明](../2026-09-18/screenshots.md)。本次工程修改仅将正式 App / Widget 的 Debug、Release 构建号从 58 提升到 60；演示版保持 59，未修改业务代码或用户数据。

## 候选身份与验证

| 项目 | 结果 |
| --- | --- |
| App ID | `6763774768` |
| 2.0 version ID | `25a0d05b-80ef-4a58-bbed-b210ddf5b3e0` |
| Build ID | `dc00d62a-c40e-4d26-a6dd-665837f9cb27` |
| 源码 HEAD | `0767a58d3849a6e491ec3567729c82b8ae1fce42`，另含本轮构建号修改 |
| 工具链 | Xcode 27.0（27A266a），Together / Release，generic iOS archive |
| IPA | `Together-2.0-60.ipa`，12,217,067 bytes |
| SHA-256 | `28cb3c9c54221758f9b475f99109c65b4bebecd3dc756a9b929ebbfea8bce7e1` |
| Apple 处理 | `VALID`，`APP_STORE_ELIGIBLE`，非豁免加密声明为 false |
| TestFlight | Internal 组有全部构建访问权；内部可测，未分发外部组 |

- Archive、App Store Connect export 成功；IPA 在干净临时目录解包后，主 App 与 Widget 的 `codesign --verify --deep --strict` 通过。正式 Bundle ID、共享组 `group.com.pigdog.together.shared`、显示名“一二”、版本 2.0（60）匹配；两者 `get-task-allow=false`。主 App 的 CloudKit 与 APNs entitlement 为 Production。
- 后台 App Group / CloudKit / Push 能力及 App、Widget 两份 `IOS_APP_STORE` profile 核验通过，有效期至 2027-09-05。实际归档保留正式数据身份，未更换证书、容器或共享存储。
- IPA 包含主 App、Widget、Rive 的隐私清单。归档的 255 个源码/工程文件 SHA-256 与上传后工作区一致；构建警告类型与 build 58 相同，无新增类型。本轮未执行单元测试、Simulator 或真机验收。
- 中英文 What to Test 已从 [testflight-notes.json](testflight-notes.json) 写入 `betaBuildLocalizations`，独立回读逐字匹配；未误改商店更新说明。
- TestFlight readiness：0 errors / 0 warnings / 0 blocking。App Store deep validation：0 errors / 3 warnings / 0 blocking；其中两条为旧订阅缺推广图，一条为网页会话过期。隐私发布状态、协议、旧订阅是否随版本提交这三项网页检查尚未重新核验，不能将 0 blocking 当作全部发布条件通过。
- Apple 保留既有 `autoNotifyEnabled=true`；本轮未调用通知、邀请或外部测试分发接口。

原始签名、归档、上传和回读证据位于忽略目录 `build/app-store-2026-10-03/candidate-60/`；关键文件为 `artifact-verification.json`、`source-provenance.json`、`build-info.json`、`version-after.json`、`validation-testflight.json`、`validation-appstore.json`、`final-verification.json`。上传 API 未返回可比对的 checksum，CLI 跳过传输校验；上述 SHA-256 是本地文件指纹，服务端成功依据是 Apple 的 VALID 状态。

## 提审前继续处理

### build 60 历史核验（2026-10-03）

生产部署后下一步准备：TestFlight readiness 再次回读 0 errors/0 warnings/0 blocking（`validation-testflight-after-schema.json`）。网页独立读取两项旧订阅，`attachedCount=0`，均 `submitWithNextAppStoreVersion=false` 且 known=true，未随下一版提交；证据 `subscriptions-attachment-after-login.json`。线上隐私 pull 为 published=true，仍为旧版 13 项声明，已备份 `privacy-before-release.json`，未发布新版标签。中英文 What to Test 已修正为生产 schema 部署完成，并与独立 list 回读逐字匹配，证据 `testflight-notes-after-schema.json`。真机执行与结果入口 [device-acceptance.md](device-acceptance.md)，全部仍待验收。

**生产 schema 已部署并回读通过。** 用户明确授权“执行部署”后，在上述容器的差异确认框执行 Deploy；Console 回执为 `Changes Deployed / The schema is deployed to Production`，Development 的 Modified 标记消失。随后独立切换 Production，核对 `CD_PersistentTaskFollow` 的 5 个模型字段、`CD_PersistentTaskLifecycleEvent` 的 11 个模型字段和 `CD_PersistentUserProfile.CD_avatarSystemName` 均存在，字段类型与索引标记匹配预览（15/29/3 个索引）。未 import/reset、未查询或修改业务记录。成功截图 `cloudkit-deployed.png`，生产回读 `cloudkit-production-follow.txt`、`cloudkit-production-lifecycle.txt`、`cloudkit-production-profile.txt` 均在 candidate-60 证据目录。schema 阻塞已解除；同一 TestFlight 2.0（60）的更新保留、同步/恢复与 App↔Widget 真机验收仍待用户完成。无需重新构建或上传。

用户完成终端登录后的复核：`web auth status` 已为 authenticated=true；重新执行 deep validation，0 errors / 2 warnings / 0 blocking，5 项 deep checks 全部 passed、0 unverified。协议 active，隐私回答已发布（不能据此认为已切换到 2.0 标签）；订阅检查仅返回“A subscription is already in App Store review”，不证明旧订阅没有附带当前提交。原始结果 `validation-appstore-login-restored.json`。当前 CloudKit 部署预览差异未变；候选使用的 TogetherCore checkout 中关注模型字段及 avatarSystemName 已复核，新增 schema 与当前模型相符。技术判断建议部署；本轮用户要求“确认第一步”，按复核理解，尚未执行生产 Deploy，等待明确部署授权。

- ASC API 独立回读仍为 2.0 / `PREPARE_FOR_SUBMISSION`，关联 build 60 和上述 build ID。`asc-5.3.4 web auth status` 为 `authenticated=false`；网页认证仍需用户本人完成，不据此推断有待接受协议。
- CloudKit Console 当前已可访问正确 team/container。只读打开 Deploy Schema Changes 的差异预览，未点击 Deploy、未 import/reset、未查询真实记录。Production schema 版本为 `e7434d40-81b4-11f1-85ef-532564efab59`；Development 为 `4f809f20-9f9c-11f1-b452-831cc286928e`。
- 已确认 Production 缺少 `CD_PersistentTaskFollow`、`CD_PersistentTaskLifecycleEvent` 两个类型及 `CD_PersistentUserProfile.CD_avatarSystemName`。预览将增加对应 15、29、3 个索引，并为新类型加入 `_creator` WRITE、`_icloud` CREATE、`_world` READ 权限；未见删除或既有字段类型替换。角色权限属于本次生产变更内容，不把汇总中的 Modify role 误写为既有记录权限已变更。
- LifecycleEvent 的 11 个模型字段与当前源码逐项对应：id/taskID/spaceID/kindRawValue/occurredAt/oldDueAt/newDueAt/oldHasExplicitTime/newHasExplicitTime/incompleteSubtaskCount/schemaVersion，另有 SwiftData 生成的 `CD_entityName` 和系统字段。部署仍需确认；正式候选生产同步验收应在部署与回读后进行。
- 完整可见 diff 与预览截图保存在 `build/app-store-2026-10-03/candidate-60/cloudkit-schema-diff.txt`、`cloudkit-schema-review.png`。没有访问或修改真实用户数据。
- 重新核对 [Apple App Privacy 规则](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)：回答对应当前可用版本，Publish 后更新产品页。具体时序：1.0 在售及 2.0 审核期间保留旧已发布标签；2.0 审核通过后仍保持 MANUAL；明确公开发布时间并确认 2.0 已可用后，立即应用/发布已准备的 DATA_NOT_COLLECTED 计划并独立回读。Apple 未提供这里所需的版本绑定原子切换保证，不声称页面与二进制同步瞬时切换。
- Apple Retrieval query：`CloudKit Production schema deployment SwiftData PersistentTaskLifecycleEvent record type fields release`；无命中 keys、无采用记录，`无需 Expert Delta`。本轮仅只读核验和文档更新，不重复构建、上传或运行 Simulator。

1. **恢复 ASC 网页登录。** 用户在本机终端执行以下命令并完成 Apple 密码与双重认证；随后重新运行 deep validation、只读核对协议和旧订阅提交关系。9 月曾确认协议已接受，本次登录失效不能据此判断协议又待接受。

   ```sh
   ~/.local/bin/asc-5.3.4 web auth login --apple-id '<Apple Account email>'
   ```

2. **CloudKit schema 已完成部署与生产回读。** 本项已完成，证据见上方；下一步验收同一候选的实际生产同步行为。
3. **用同一 build 60 做真机验收。** 生产 schema 核验后，从 TestFlight 选择 2.0（60）；检查覆盖更新的数据保留、任务/定期创建编辑完成、下个中国工作日与批量推迟（含失败重试）、OCR 草稿确认、提醒/实时活动/Widget、iCloud 同步恢复和隐私链接。恢复测试需保护原数据，不删除唯一设备上的真实数据。既有演示截图不构成本候选的运行验收。
4. **安排隐私标签切换。** 2.0 的 `DATA_NOT_COLLECTED` 计划已在旧记录中准备，但当前线上版本仍为 1.0。Apple 要求线上隐私回答对应当前可用版本，且发布修改会立即生效，因此不提前把 2.0 标签发布到 1.0 页面；结合实际上线时间执行并回读。[Apple App Privacy 管理规则](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)。
5. 上述事项完成后重新评估提审条件。保持手动发布，不把 TestFlight 可用或 API 检查通过视为公开发布完成。

## 继续核验的 CLI

```sh
~/.local/bin/asc-5.3.4 --profile YierRelease versions view --version-id 25a0d05b-80ef-4a58-bbed-b210ddf5b3e0 --include-build --include-submission
~/.local/bin/asc-5.3.4 --profile YierRelease validate --app 6763774768 --version-id 25a0d05b-80ef-4a58-bbed-b210ddf5b3e0 --platform IOS --deep
~/.local/bin/asc-5.3.4 --profile YierRelease validate testflight --app 6763774768 --build-id dc00d62a-c40e-4d26-a6dd-665837f9cb27
```

Apple Knowledge query：`App Store distribution archive CloudKit production schema provisioning profile Widget extension entitlements release`；无命中 keys、无采用记录，结论为“无需 Expert Delta”。沿用 ASC CLI、既有发布记录与项目阶段记忆 Skill；本轮无需新增 Skill。
