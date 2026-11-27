# 一二 / OneTwo 2.0 发布记录

> 当前候选已于 2026-10-03 更新为 **2.0（60）**，并关联 ASC 2.0 草稿；最新构建、验证和待办见 [10 月发布记录](../2026-10-03/README.md)。下文 build 58 的构建与登录检查为 9 月历史结果，网页会话目前已过期。

本轮目标：通过 ASC CLI 更新完整商店资料，并上传当前新版候选。App ID `6763774768`，iOS version ID `25a0d05b-80ef-4a58-bbed-b210ddf5b3e0`，app info ID `3d2c6797-d0b4-47ae-bedd-b7f0e746340b`。线上仍为 1.0 (47)，2.0 为 PREPARE_FOR_SUBMISSION，保持 MANUAL 发布。

## 已完成

- 用户确认中文商店名“一二：待办清单与提醒事项”、副标题“日常计划、定期任务与执行回顾”；英文名最终选定 **OneTwo: Tasks & Reminders**，副标题 **Plan your day. See progress.**。Yier 方案已放弃。
- `metadata/` 四份文件包含中英文名称、副标题、描述、关键词、推广文案、更新说明、政策/支持/营销网址；18 个字段已通过 ASC 写入并独立回读匹配，dry-run 无剩余差异。
- 更新 2.0 审核说明，移除旧版 Sign in with Apple、双人协作和 Pro 购买指引；原有审核联系字段保留，不复制到仓库。
- 补齐年龄分级新增的 socialMedia / socialMediaAgeRestricted=false；仍为 4+。分类保持 Productivity / Lifestyle，当前美国价格 0 USD，未改销售区域或价格。
- 法律网站独立仓库 `kb24123456/together-app-legal` 已发布 v2 政策、条款、支持页，保留旧政策；部署提交 `6424fc6149c472ffb187c46aca8a838d63589fd1`，GitHub Pages built，三个公开链接均 HTTP 200 且包含本轮日期，无草稿标识。
- 主 App / Widget 为 2.0 (58)，显示名“一二”；App 内关于页、权限说明、隐私/条款摘要、反馈名称和联系邮箱与当前产品一致，法律链接替换 example.com。
- 隐私清单移除旧版账号方案遗留的数据收集声明；主 App 与 Widget 补齐 App Group UserDefaults 原因 `1C8F.1`。证据和 ASC 标签边界见 [privacy-evidence.md](privacy-evidence.md)。

- 2026-10-03 用户批准第四版宣传图后，通过 ASC CLI 上传中文 `zh-Hans`、英文 `en-US` 各 6 张。独立回读全部 `COMPLETE`，文件 MD5、尺寸与顺序匹配；已备份并移除 2.0 草稿旧 6 张截图，线上 1.0 截图未变。详情见 [screenshots.md](screenshots.md)。

## 构建和上传

使用本机 Xcode 27.0 (27A266a)、macOS 27.0 (26A428)，与 Apple 2026-09-14 正式发布记录一致。主 App 和 Widget 分发证书、App Group / iCloud 能力、描述文件有效期已核对；原签名、Bundle ID、CloudKit 容器和数据身份保留。

Release archive 和 App Store Connect export 均成功，最终 IPA 为 `Together-2.0-58.ipa`（12,163,952 bytes），SHA-256 为 `2d7f12229ec76e7e3c5be8cf44f14aa158de672cd4f1d7f0578b4586e0c7a560`。解包检查主 App / Widget 版本、显示名、App Group、分发签名均通过；主 App CloudKit 与 APNs 为 Production，两者 get-task-allow=false。实际包包含主 App、Widget 和 Rive 隐私清单。API 上传完成，Apple processingState=VALID，build ID `7857f2ae-6602-420b-9dad-25b35a663d71`；已关联 2.0 草稿。TestFlight Internal 组具备访问权限，internalBuildState=IN_BETA_TESTING；外部组未分发。中英文 What to Test、Beta 描述/网址及审核联系信息已补齐。未真机验收。

本机产物和原始回读位于忽略目录 `build/app-store-2026-09-18/`；元数据变更前备份为 `remote-before/`，最终回读为 `remote-final/`。

## 尚未完成

1. App Privacy 仍待随发布切换：已备份线上 13 项旧版收集声明，`privacy-2.0.json` 和只读 plan 已准备（新增 DATA_NOT_COLLECTED，移除旧 13 项）。由于 1.0 仍在售，apply 也可能影响 published-state，未提前把新版隐私行为发布到旧版页面；上线前结合实际版本再 apply/publish/回读。
2. 当前 CloudKit V4 production schema 尚未重新核验；`cktool get-teams` 返回未配置 management token。历史 7 月记录不能证明新增履历字段已在 production。不得盲目 import/reset schema。
3. 同一上传候选的真机验收：旧版覆盖升级、任务/定期创建编辑完成、OCR 草稿确认、提醒/实时活动、Widget 最新渲染、iCloud 同步/恢复、隐私链接。未运行 Simulator、未安装设备、未删除或重装用户 App。
4. 尚未提交审核或对公众发布；未调用外部测试邀请/通知接口，Apple 既有 autoNotifyEnabled 配置保持不变。旧内购记录未删除或改销售状态；通过 web review 确认两个订阅 submitWithNextAppStoreVersion=false、attachedCount=0。

## 网页登录与协议

asc 4.11.0 登录触发 Apple 已停用 Olympus 接口 404。已下载官方 5.3.4 并核对 SHA-256，独立安装为 `~/.local/bin/asc-5.3.4`；用户完成登录，后续回读 authenticated=true。用户处理协议后，`web agreements status` 回读 pending=false，原协议阻塞已解除。凭据仅由 CLI 的本机安全存储管理，不写入项目。

## 验证

- `asc metadata validate --dir docs/app-store/2026-09-18/metadata`：4 files, 0 errors, 0 warnings。
- `asc metadata ... --dry-run`：0 adds / 0 updates / 0 deletes；回读 18 字段一致。
- `--check-urls` 在本机把 GitHub Pages 解析结果判为非公网，不能记为通过；改用独立 HTTP 检查确认最终三个公开网址的状态和实际页面内容。
- Swift frontend parse、plist lint、`git diff --check` 通过。未改业务逻辑，未新增或运行单元测试。
- Release archive / export 与签名检查成功；存在既有 Swift 6 并发兼容警告，未在发布资料任务中扩展修复。
- TestFlight readiness：0 errors、0 warnings、0 blocking；中英文 Beta 测试说明已独立回读匹配。
- ASC 5.3.4 App Store deep validation：0 errors、0 blocking，5 项 deep checks 通过；2 条 warning 均为未随本次提交的旧订阅缺少推广图片。自动检查仍读取旧截图和旧版已发布隐私标签，不能据此认定已满足本次提审条件。
- Xcode 枚举设备时提示本机 CoreSimulator 组件旧；未启动 Simulator，generic iOS archive 不受该提示阻断。

## 继续执行的 CLI

凭据仍使用系统钥匙串 profile `YierRelease`（此名称是凭据标签，与最终英文品牌无关）。

```sh
asc --profile YierRelease status --app 6763774768 --include app,builds,appstore,submission
~/.local/bin/asc-5.3.4 --profile YierRelease validate --app 6763774768 --version 2.0 --platform IOS --deep
~/.local/bin/asc-5.3.4 web auth login --apple-id '<Apple Account email>'
~/.local/bin/asc-5.3.4 web privacy pull --app 6763774768 --out build/app-store-2026-09-18/privacy-before.json
```

所有条件满足后再执行 App Review 提交；审核通过后仍需手动 release，不自动改为审核后立即发布。

## 参考与 Retrieval Evidence

- [Apple 正式发布记录](https://developer.apple.com/news/releases/)
- [公开隐私政策](https://kb24123456.github.io/together-app-legal/v2/privacy-policy/)
- [公开服务条款](https://kb24123456.github.io/together-app-legal/v2/terms-of-service/)
- [支持页面](https://kb24123456.github.io/together-app-legal/v2/support/)

Apple Knowledge query：`App Store distribution archive CloudKit production schema provisioning profile Widget extension entitlements release`。命中 keys 与采用记录均无，结果为“无需 Expert Delta”。

## CLI 复用注意

TestFlight What to Test 必须使用 `asc builds test-notes`（betaBuildLocalizations）。`asc build-localizations` 实际关联 App Store 版本的 whatsNew，不可用于测试说明；本轮发现后已恢复商店更新说明，重新回读确认商店 18 字段无差异，并独立核对真正 betaBuildLocalizations。
