# 使用全能签试装 WatchMood

已通过手机和手表编译、10 项基线边界检查及内嵌 Watch App 结构验证。尚未签名或真机测试。

[直接下载 GitHub 构建产物](https://github.com/QIEr04/2048-game/actions/runs/48597302171/artifacts/16429813007)（需登录）。

## 下载

在 Safari 登录 GitHub，打开 [增强版构建运行](https://github.com/QIEr04/2048-game/actions/runs/48597302171)。确认运行成功后，在 Artifacts 下载 WatchMood-unsigned-IPA，保存到“文件”并解压外层 ZIP，取出 WatchMood-unsigned.ipa。

## 全能签操作

不同版本界面可能不同。通常可以在“设置 → 导入文件”选择 IPA，或在“文件”App 通过共享菜单尝试交给全能签打开。导入后在资源 / 应用列表选择“心绪”对应安装包，进入签名操作，选择已有且有效的证书和描述文件，完成签名并按提示安装。若你的版本提供“签名后安装”，可以使用；以实际界面为准。

首次试装请保留原 Bundle ID，不启用多开、不删插件、不删 Watch 子应用，不添加无关注入库。若证书只能签某个固定 ID，则需同时正确修改手机、手表 Bundle ID 和手表的配套手机 ID；仅修改手机 ID 可能导致手表安装失败。

**没有查到全能签对内嵌 watchOS App 的官方兼容承诺，不能保证你当前版本可以正确重签手表子应用。** 本 IPA 编译和打包验证覆盖嵌入结构，无法替代你的证书、描述文件和实机测试。

安装手机 App 后，打开系统 Watch App → 我的手表 → App / 可用 App，找到“心绪”并点安装。手表需与手机配对连接。手机与手表首次读取健康数据时都应完成系统授权。

手机成功、手表失败时，请保留完整错误提示。先检查签名后仍有 Watch/WatchMoodWatch.app，再查手表描述文件、设备 UDID、配套 ID 和系统兼容性。不要通过开启所有证书权限来尝试修复。

完整要求见 [通用安装指南](WatchMood/INSTALL.md)。若手表暂时装不上，手机端可先读取已经同步到手机健康 App 的手表数据。

参考：[全能签站点](https://sign.nuosike.com/signall)、[IPA 自签操作记录](https://missuo.me/posts/sign-ios-app/)、[Apple 手表 App 安装方法](https://support.apple.com/en-us/109023)。第三方资料仅支持一般 IPA 导入流程，不构成 watchOS 支持证明。
