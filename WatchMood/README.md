# 心绪 WatchMood — 独立原型

设备目标：Apple Watch Series 10、用户报告 iOS 27；最低支持 iOS 17 / watchOS 10。当前状态：源码初稿，等待云端编译验证。没有生成可安装 IPA，不宣称可自动识别具体情绪。

## 已实现

- iPhone（iOS 17+）及 Apple Watch（watchOS 10+）SwiftUI 界面。
- 主动请求只读 HRV SDNN 权限，读取最近 29 天数据，显示采样时间。
- 取历史每天的 HRV 中位数，再取日中位数的中位数作为参考；至少需 7 个历史日，排除最新采样所在日，超过 6 小时不显示趋势。
- ±20% 仅为原型阈值，没有科学验证，不代表情绪概率、压力评分或诊断。运动、睡眠、感染及采样条件均可能影响结果。
- 主动记录开心、平静、紧张、难过、生气；本设备保留最近 1000 条，可删除。iPhone 和手表记录目前独立，没有实现同步。
- 不上传健康数据，不接入服务器，不使用模拟数据填补真实数据空缺。

## 无 Mac 开发与构建

本应用位于仓库 `WatchMood/` 目录，工作流位于根目录 `.github/workflows/watchmood.yml`。GitHub Actions 会在 macOS 构建机安装 XcodeGen，生成 Xcode 工程并编译手机和内嵌手表 App。`workflow_dispatch` 支持从 Actions 页面手动运行。

构建产物为未签名 `.app`，**不能直接安装**。首次运行需检查 Actions 日志；当前 Windows 环境未做 Apple SDK 编译。GitHub macOS 构建可能使用账户配额或产生费用，应在账户 Billing 页面检查。

## 真机签名所需配置

1. 确定两个 Bundle ID，把 `project.yml` 中的 `com.example.WatchMood` 和 `com.example.WatchMood.watchkitapp` 替换为你的标识，同时更新 `WKCompanionAppBundleIdentifier`。
2. 在开发者账户中为手机和手表 App ID 分别启用 HealthKit，并生成匹配的 provisioning profile。开发或 Ad Hoc 安装还需要匹配相应设备；手机描述文件不等于手表描述文件。
3. 签名证书需包含私钥（通常为 .p12）。证书及密码、两个描述文件仅通过仓库 Settings → Secrets and variables → Actions 配置，不能提交源码或发送到聊天。
4. 签名方式及设备信息确认后，再增加对应的 archive/export 工作流。当前仓库只提供不需要证书的编译流程，没有配置签名或 TestFlight 上传。
5. 安装到真机后，仍需分别在系统健康授权界面允许读取。HealthKit 不允许 App 确认用户是否拒绝了读取权限，因此无数据时显示“没有可读取数据”，不会断言授权成功。

手机签名成功不意味着手表端一定能部署。需根据开发、Ad Hoc、企业或 App Store 分发类型分别确认安装路径，尤其是第三方代签证书的手表支持。

## 验证清单

- Actions 编译通过，产物包含 Watch 子应用。
- 真机测试：允许权限、拒绝权限、没有 HRV、历史不足、过时数据、刷新错误。
- 记录情绪后重启仍保留，删除后重启不再显示。
- 修改 Bundle ID 后，两个目标的描述文件与 HealthKit entitlement 匹配。

## 项目调研（2026-12-11）

| 项目 | 可参考内容 | 许可与取舍 |
| --- | --- | --- |
| [HealthCards](https://github.com/halilozel1903/HealthCards) | HealthKit 查询及 iPhone/Watch UI 组件 | 已读取 LICENSE，MIT；若未来引入代码需保留版权及许可。本原型未复制其代码。 |
| [Veyra](https://github.com/diegoperezg7/Veyra) | 展示生理趋势及缺失数据处理的产品案例 | 已读取 LICENSE：All Rights Reserved，无复用许可；不使用其代码、公式、设计或资源。 |
| [EmoHunter](https://github.com/inin-zou/EmoHunter) | README 描述结合表情、语音和 Watch 生理数据的情绪交互 | 是多服务原型方向，README 的准确性声明未经独立验证；未核实复用许可，不引入源码。 |

本项目为独立实现，不含上述项目源码或训练模型。目前没有能可靠判断开心/难过的训练模型；若需要个性化情绪推断，下一阶段应先设计自评标签采集、活动情境过滤和独立验证方案。

参考：
- [Apple HealthKit 授权](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data)
- [GitHub macOS 签名指南](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)
