# 心绪 WatchMood

独立实现的 iPhone + Apple Watch 生理趋势和情绪日记原型。设备目标为 Apple Watch Series 10、用户报告的 iOS 27；最低支持 iOS 17 / watchOS 10，实际新系统兼容性需真机验证。

## 功能

HRV 个人基线（至少 7 个历史日，按日中位数计算）、近 7 天图表、最近心率及静息心率、采样前步数背景、情绪强度打卡、本地历史、手机 CSV 分享、删除记录、一分钟呼吸引导。数据留在设备内，手机与手表的日记暂不自动同步。

这不是经过验证的情绪识别模型。不会把生理变化直接解释为开心、难过或焦虑；±20% 是未验证的展示阈值。缺失数据不会补零，超过 6 小时的 HRV 不用于展示当前趋势。

## 构建与安装

应用位于 WatchMood/，工作流位于根目录 .github/workflows/watchmood.yml。GitHub macOS runner 运行 10 项基线边界检查，使用 XcodeGen 生成工程，编译手机和内嵌手表 App，验证配套 ID、真机平台和 Watch 子应用后打包未签名 IPA。

请先阅读 [下载与安装指南](INSTALL.md)。无证书也能编译，但安装必须为手机和手表分别提供匹配的有效签名与描述文件。产物包含未签名 IPA 和指南，保留 30 天。当前不包含自动签名或 TestFlight 上传。

## 调研与许可

- [HealthCards](https://github.com/halilozel1903/HealthCards)：已核实 MIT，可参考 HealthKit 查询及界面组件方向；当前没有复制其源码。
- [EmoHunter](https://github.com/inin-zou/EmoHunter)：README 描述多模态情绪交互；仅作功能调研，未采用其代码、模型或准确性声明。
- [Veyra](https://github.com/diegoperezg7/Veyra)：LICENSE 为 All Rights Reserved，不使用其代码、公式、设计或资源。

本项目全部应用逻辑独立编写，无服务器或第三方 AI 依赖。健康读取授权由用户在真机系统界面授予。图表、HealthKit 和 SwiftUI 使用 Apple 系统框架。
