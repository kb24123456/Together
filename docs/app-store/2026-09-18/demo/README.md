# 一二·演示：真机截图环境

这是与日常使用版并存的本地签名 App，Scheme 为 **Together-Demo**，配置 **Demo**，版本 **2.0 (59)**。复用 2.0 的真实页面、任务编辑、OCR、执行回顾和小组件；不是界面模型图，不上传到 App Store 或正式 TestFlight。

## 使用

1. 在 iPhone 打开名称为 **一二·演示** 的 App。首次打开自动生成示例数据；以后再次打开保留你在演示版的修改，不重复插入。
2. 首页已准备 8 条待办：周末采购、阅读、分享、散步、整理桌面、短途假期、浇水和旅行照片。打开“周末采购”或“安排一次短途假期”可展示备注与子任务。
3. 切换“定期”，可以看到日、周、月共 6 项安排。示例任务默认不设提醒，避免拍摄期间弹出示例闹钟。
4. 首页“本周 N” →“执行回顾”可查看由过去 35 天示例完成记录计算的周/月统计；数据包含首次排期与部分推迟记录，未硬编码统计数字。
5. OCR 页面需要实际扫描。将同目录 `ocr-source.txt` 的内容写在纸上或显示在另一块屏幕上，用演示版扫描并停留在草稿确认页；拍完前不必确认导入。
6. 添加桌面小组件时，选择 **一二·演示** 下的“今日概览”。演示版至少启动过一次并进入首页后再添加。正式版的小组件不会读取这些示例数据。

示例日期以首次启动时本地日期为基准。连续截图尽量在同一天完成；不要修改系统时间来配合截图。资料均为虚构，可以在演示 App 内自由编辑。需要重新布置日期时，调整演示任务即可，不要在日常 App 中清空数据。

完整页面顺序与标题见 [截图清单](../screenshots.md)。保持最终商店版的真实页面和功能；演示版的“仅本机”状态、独立名称及安装细节无需出现在商店素材里。

## 构建与安装

本机 Xcode 打开 `Together.xcodeproj`，选择 **Together-Demo** 和物理 iPhone，Run 即可。注意不要选择普通 Together Scheme 来覆盖日常 App。

也可从仓库根目录运行：

```sh
# 构建并检查签名，不安装
bash scripts/prepare_screenshot_demo.sh

# 构建、检查设备描述文件、单独安装并打开演示版
bash scripts/prepare_screenshot_demo.sh '<iPhone UDID>'
```

物理设备需要解锁、信任电脑并启用开发者模式。脚本只安装 `com.pigdog.Together.demo`，不卸载其他 App；若签名或隔离校验失败会停止。iOS 运行、布局与截图仍由用户真机验收。

## 隔离约束

| 项目 | 日常版 | 演示版 |
| --- | --- | --- |
| App Bundle ID | com.pigdog.Together | com.pigdog.Together.demo |
| Widget Bundle ID | com.pigdog.Together.TogetherWidget | com.pigdog.Together.demo.widget |
| App Group | group.com.pigdog.together.shared | group.com.pigdog.together.demo |
| SwiftData 文件 | Together.store | TogetherDemo.store |
| CloudKit | 原有 private database | `.none`，无 iCloud entitlement |
| URL scheme | together | together-demo |

`TOGETHER_DEMO` 只在 Demo 配置编译。正式 Debug/Release 无开关、无导入示例入口，不编译 `ScreenshotDemoData`。演示启动先检查 Bundle ID、共享组标识及目录可访问性，不匹配即失败；共享组不可访问时不回退到另一数据库。首次种子写入使用一个 save，数据库非空且不属于演示身份时拒绝覆盖，失败回滚。UserDefaults、头像文件及通知权限随独立 App 沙盒隔离。

示例使用当前完整 V4 schema，不修改数据库模型、迁移或正式版同步语义。Widget 继续只读取快照；桌面图与真实交互需要用户确认。普通版 2.0 (58) 的上传候选保持原状。

## 验证与证据

- 2026-09-18：演示版已通过 `devicectl` 安装并启动于已配对的物理 iPhone。安装前后回读确认原 `com.pigdog.Together` 1.0 (57) 安装元数据相同，新增 `com.pigdog.Together.demo` 2.0 (59)；未打开、修改或删除原 App 的任务数据库。
- `ScreenshotDemoTests` 6 项已在 macOS 临时 Swift Package 中实际执行通过，使用当前模型、种子源文件和 TogetherCore 1.1.0：身份拒绝、示例完整性、幂等且保留修改、拒绝混入已有数据、履历/回顾语义、深链隔离。
- Demo 签名 `build-for-testing` 与正式 Debug 配置 generic iOS 无签名 `build-for-testing` 均通过；iOS 测试只编译，未在设备或 Simulator 运行。正式 App/Widget 仍为 2.0 (58)，其二进制不包含 ScreenshotDemoData。存在既有并发兼容等警告，本轮未扩展修复。
- 签名构建与最终 app/appex 的 Bundle ID、版本、URL scheme、entitlements、profile 和设备覆盖由 `scripts/verify_demo_bundle.py` 检查。
- 开发签名 IPA：`build/screenshot-demo/OneTwo-Demo-2.0-59.ipa`，15,716,734 bytes，SHA-256 `f22da1c2909d946e4fc9727c5a685b8284a00a1a0f90556dab3dc38832b0c010`。仅供已注册设备使用，不能提交正式 App 的 TestFlight。
- 尚未验收物理设备上的页面布局、OCR、Widget 显示和深链跳转。读取演示 Widget 根目录快照被 devicectl 的允许目录规则拒绝，因此未用文件回读声称 Widget 运行验证通过；没有为绕过该限制修改正式存储布局。
- Xcode 27 在工程树外使用独立 Info.plist 时需显式提供基础 CFBundle 字段；已补齐，App Intents 元数据处理通过。构建/测试临时产物放系统临时目录，避开 Desktop File Provider 给包目录附加 FinderInfo 导致的签名失败。
- 原始日志、后台能力回读与安装结果保存在忽略目录 `build/screenshot-demo/`；不记录凭据或用户任务内容。
- Apple Knowledge query：`Isolate SwiftData CloudKit and App Group widget storage for an on-device screenshot demo build without modifying production user data`；命中 keys / 采用记录均无，结论“无需 Expert Delta”。[Apple ModelConfiguration 文档](https://developer.apple.com/documentation/swiftdata/modelconfiguration)确认 `.none` 禁止托管 CloudKit 同步。

这套环境用于商店素材，不替代正式候选的覆盖升级、生产 iCloud 同步与恢复验收。

本轮沿用现有 Skill，通过 Demo Scheme、签名校验脚本和本文复用流程，无需新增 Skill。
