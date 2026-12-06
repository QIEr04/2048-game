# 2048 · 慢慢来

iPhone 原生 SwiftUI 小游戏，iOS 16.0 及以上。四向滑动或点方向按钮；连续回撤最多 100 步，恢复棋盘及得分；自动保存棋盘、回撤记录和最高分；新游戏保留最高分；达成 2048 后可继续挑战；游戏结束可回撤。

1.1.0：增加棋子实际位移、合并弹跳与新棋子出现动画；新棋子为 2 的概率 80%，为 4 的概率 20%。系统开启“减弱动态效果”时直接更新棋盘。动画过程中可随时回撤或开始新游戏，立即取消旧动画。

## 无 Mac 构建 IPA

1. 在 GitHub 创建一个仓库，把**本目录内的全部文件**上传到仓库根目录。必须包含隐藏目录 `.github/workflows/build-ipa.yml`。
2. 打开仓库的 **Actions → Build iPhone IPA → Run workflow**。首次启用 Actions 时按页面提示启用。默认分支为 main/master 时，推送也会触发构建。
3. 等待构建成功，在该次运行页面的 **Artifacts** 下载 `Quiet2048-unsigned-IPA`。
4. 解压下载的 ZIP，得到 `Quiet2048-unsigned.ipa`。
5. 将 IPA 传到你的 iPhone，在你现有的签名工具内签名并安装。

这是**供重新签名的未签名 IPA**，不能直接点开安装。构建流程不需要 Apple ID、开发者账号、证书或密码。实际安装的签名、有效期和设备支持由你使用的手机签名工具决定。无须在 GitHub 或聊天中提供 Apple ID 密码、证书私钥等资料。

云端使用 GitHub 托管的 macOS runner、Xcode 和 XcodeGen；GitHub 账号的 Actions 可用额度或计费规则适用。源码包本身不是 IPA；必须执行一次成功的云端构建才会产出真实的 iOS 二进制。

## 本地与检查

在 Mac 执行 `brew install xcodegen`，再执行 `xcodegen generate` 生成 Xcode 工程。构建命令见工作流。

规则检查：`swiftc App/GameEngine.swift Tests/main.swift -o /tmp/test-2048 && /tmp/test-2048`。
云端先检查合并方向、禁止连锁合并、计分、无效移动、回撤、保存恢复、结束判定和随机棋局，再构建真机 App。

Windows 源码准备环境没有 Xcode 或 Swift，不能在该环境验证 Swift 编译或 iPhone 运行效果；以 Actions 的检查及构建结果、签名后的真机体验为准。

## 文件

- `App/GameEngine.swift`：规则、回撤和可序列化存档。
- `App/Game2048App.swift`：界面、手势、方向按钮、触觉反馈和自动存档。
- `App/Assets.xcassets`：应用图标。
- `Tests/main.swift`：规则检查程序。
- `project.yml`：XcodeGen 工程说明。
- `.github/workflows/build-ipa.yml`：云端检查、编译与 IPA 打包。

构建参考：[GitHub macOS runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)、[XcodeGen](https://github.com/yonaskolb/XcodeGen)。
