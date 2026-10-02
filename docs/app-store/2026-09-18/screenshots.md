# 2.0 真机截图清单

截至 2026-09-19 凌晨，用户已提供桌面 `截图/` 素材，并明确授权通过 iPhone 镜像操控独立演示版补拍。已完成 6 张中文宣传图首版，**待用户审核，未上传 ASC**；英文版待中文视觉方向确认。ASC 2.0 中文草稿仍继承旧版 6 张图，不能用于此次提交。未启动 Simulator，未使用生成式画面冒充 App。

审核入口：`/Users/papertiger/Desktop/一二-AppStore-宣传图/首版待审核/index.html`；原尺寸 PNG、ZIP、manifest 与真机精选在同目录。可编辑工程在相邻 `editor/`，基于 [ParthJadhav App Store Screenshots](https://github.com/ParthJadhav/app-store-screenshots) 的 MIT 模板；复用其设备框和导出器，采用本产品真实 PNG 小球与截图。X 公开帖索引中有推荐，但未直接核验原帖实时互动数据，不把点赞量作为已核实事实。

截图应展示与最终 TestFlight 候选 2.0 (58) 一致的真实页面和功能。用户已授权准备独立的 **一二·演示 2.0 (59)**，使用隔离的本地示例数据在物理 iPhone 拍摄，安装和页面指引见 [演示版说明](demo/README.md)。无需改动日常 App 的真实数据。避开私人信息、通知横幅、调试覆盖层和键盘遮挡；保留真实安全区域，App 屏幕内不改写控件或补画不存在的功能。

当前首版按小球陪伴感组织为 6 张，黑白和浅灰为主、暖红与浅蓝少量点缀。App 屏幕内保持真实画面；图外放大的小球来自 App 已有品牌素材。

| 顺序 | 内容 | 首版中文标题 | 素材来源 |
| --- | --- | --- | --- |
| 01 | 首页待办，微笑小球 | 小事一件件，日子慢慢好。 | 补拍 `01-home-alive-05.png` |
| 02 | 假期计划详情，拿笔小球 | 你写下计划，它认真陪着。 | 补拍 `07-holiday-plan-02.png` |
| 03 | 保存后的确认胶囊 | 每次调整，都有回应。 | 补拍 `04-save-confirmation-07.png` |
| 04 | 每周定期任务 | 重复的事，有自己的节奏。 | 补拍 `05-weekly-rhythm.png` |
| 05 | 真实实时活动卡片 | 牵挂的小事，抬眼就看见。 | 用户提供 `IMG_7422.jpg` |
| 06 | 本周已完成列表 | 做过的小事，都算数。 | 用户提供 `IMG_7419.PNG` |

补拍全量素材在 `/Users/papertiger/Desktop/截图/一二演示补拍/`。精选另包含首页睁眼、眨眼状态；有键盘误编辑、实体锁屏、通知或私人内容的过程截图不进入宣传图和公开素材目录。拍摄期间只操作演示版，临时更改的优先级和关注状态已恢复；这不抹除演示版可能记录的操作履历。

镜像时 `devicectl` 主屏幕截图返回实体锁屏。此次改为枚举并捕获 Wireless display，再从 3840×2880 framebuffer 的左上角精确提取 1206×2622 App surface；没有缩放、补画或改写截图。当前设备不支持 devicectl 录屏/状态栏覆盖，因此原图保留真实时间和状态。不要硬编码本次 display UUID，下次需重新枚举。

验证：编辑器 `pnpm exec tsc --noEmit` 通过；浏览器实际导出返回 6 PNG 成功，未见控制台 warning/error；六张均为 1320×2868、sRGB、RGB 无 alpha，manifest 记录 SHA-256。已检查整组缩略图和审核页图片加载。未改 iOS 源码或重新构建，拍摄不替代正式候选升级/同步验收。

演示内容可用“读完一本书的一章”“整理旅行清单”“准备周五分享”“给绿植浇水”等。不要在用户真实数据上批量造任务或删除记录；请在用户允许的演示环境中准备。

原始 PNG 保留原分辨率即可，素材目录建议 `docs/app-store/2026-09-18/screenshots/raw/`。不要通过聊天软件压缩。当前 App 为 iPhone-only，不需要 iPad 截图。

Apple 当前接受的 6.9 英寸竖版尺寸为 1320×2868、1290×2796、1260×2736；6.5 英寸为 1284×2778 或 1242×2688。每组 1–10 张 PNG/JPEG，无透明通道。先按用户真机原图确定合适规格，不拉伸界面。完整规格见 [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)。

上传前核验顺序、真实界面、隐私遮挡、像素尺寸及 alpha；通过 `asc screenshots upload --dry-run` 检查目标版本与 locale。新图完整上传并回读为 COMPLETE 后，移除该草稿中所有旧版图组，避免小尺寸回退到过时画面；不触碰线上 1.0 图组。英文组可使用真实中文 UI 配英文标题，不伪造未实现的英文界面。
