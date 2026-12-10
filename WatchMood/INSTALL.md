# 心绪 WatchMood 下载和试装指南

本包为 **未签名 IPA**。编译成功不等于可以直接安装；你现有的签名工具必须同时处理手机 App 和内嵌的 Watch App。

## 下载

1. 在浏览器登录 GitHub，打开 https://github.com/QIEr04/2048-game/actions ，选择 **WatchMood IPA**。
2. 打开 `codex/watchmood` 分支最近一次绿色成功的运行。
3. 在页面底部 **Artifacts** 点击 **WatchMood-unsigned-IPA**，下载 ZIP（本工作流保存 30 天）。
4. 用“文件”App 或电脑解压，得到 `WatchMood-unsigned.ipa` 和本指南。导入签名工具的是 IPA，不是外层 ZIP。

## 使用现有签名工具试装

1. 导入 `WatchMood-unsigned.ipa`。保留内嵌 `Watch/WatchMoodWatch.app`；不要选择删除插件、扩展或 Watch 子应用。
2. 如果工具要求修改 Bundle ID，手机 ID 和手表 ID 必须一起调整，并让手表 `WKCompanionAppBundleIdentifier` 等于手机的新 ID。源码默认是 `com.example.WatchMood` 和 `com.example.WatchMood.watchkitapp`。
3. 为两个 App 使用有效的签名及各自匹配的描述文件，并保留 `com.apple.developer.healthkit` 权限。只有手机描述文件可能无法完成手表安装。不要随意开启截图中所有其他权限。
4. 完成签名后按现有工具流程安装 iPhone App，打开“心绪”，点“读取 / 刷新健康数据”，允许 HRV、心率、静息心率、步数读取。
5. 保持手表与 iPhone 配对并连接。打开 iPhone 的 **Watch → 我的手表 → App / 可用 App**，查看是否有“心绪”，若出现则点“安装”。系统版本不同菜单可能略有不同。
6. 在手表上打开“心绪”，同样主动点读取并完成健康授权。HRV 为系统已有采样，并非持续实时监测。初期没有足够历史数据时会显示“建立基线中”。

**签名工具若不支持内嵌 watchOS App，或没有手表描述文件，本指南不能保证通过试装。当前没有证书，无法替你验证签名、安装或上架 TestFlight。**

## 内嵌手表应用的要求

- 本版最低 iOS 17、watchOS 10；S10 型号满足硬件方向，但实际系统仍需达到最低要求。iOS 27 / 实际 watchOS 兼容性需在你的设备上验证。
- IPA 中须包含为 WatchOS 真机构建的 `Payload/WatchMood.app/Watch/WatchMoodWatch.app`。构建脚本会验证它存在并核对平台及配套 ID。
- 两个 App 都必须有效签名，Bundle ID、开发团队、描述文件及 HealthKit 权限需互相匹配。安装工具必须保留并正确签名内嵌应用。
- 对 Development / Ad Hoc 分发，需在开发者账户注册相应手机和手表的 UDID，并使用包含对应设备的有效描述文件。App Store / TestFlight 分发采用不同流程，无需把每位用户的设备加入 Ad Hoc 列表。
- Development 签名的本地测试通常需要手机与手表开启开发者模式；App Store / TestFlight 不需要。开发者模式选项可能在完成开发设备配对前不出现，不能保证仅凭手机签名工具就能启用。
- 安装成功后仍需健康数据授权；签名权限不能代替用户授权。

## 遇到问题如何判断

| 现象 | 下一步 |
| --- | --- |
| 手机也安装失败 | 保留签名工具完整错误，核对证书有效期、描述文件、设备登记和 ID。 |
| 手机成功，Watch 中没有“心绪” | 检查签名后的 IPA 是否仍有 Watch 子应用，以及两个 ID 是否匹配；工具可能移除了子应用。 |
| 手表安装失败 | 核对手表描述文件、UDID、签名权限、系统版本和开发者模式；仅有手机 HealthKit 权限不足以定位原因。 |
| 安装成功但没有数据 | 在健康设置检查读取授权，确认有实际 HRV 采样；没有读取权限和没有样本都会表现为空。 |

若手表无法安装，手机端仍可尝试读取已同步到 iPhone 健康 App 的 Apple Watch 数据。情绪记录目前各设备独立保存，不会自动同步；删除记录只影响本设备。

## 功能与边界

已实现：HRV 个人基线、采样时间及过时提示、近 7 天趋势图、最近心率与静息心率、HRV 采样前 10 分钟步数背景、情绪及 1–5 强度打卡、手机 CSV 分享、记录删除、一分钟呼吸引导。

无服务器、无账号、无模拟数据补齐。情绪来自自评，HRV 偏低不等于焦虑或难过。±20% 为未验证原型阈值；少步数不能排除运动、睡眠或其他影响。没有提供经过验证的自动情绪分类模型、持续后台监测或手机手表同步。

## 官方参考

- GitHub 下载产物：https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts
- Apple 安装手表 App：https://support.apple.com/en-us/109023
- Apple 配套 ID 与团队设置：https://developer.apple.com/documentation/watchconnectivity/transferring-data-with-watch-connectivity
- Apple 设备登记与安装排错：https://developer.apple.com/library/archive/technotes/tn2319/
- Apple 开发者模式：https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/
