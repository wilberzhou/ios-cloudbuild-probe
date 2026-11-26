# iOS 云端编译套件（Windows 本机驱动）

> 结论先讲：**Windows 上不存在能编译 iOS 的本地工具链**——没 Xcode、没 iOS SDK、没模拟器，
> 也没有合法的虚拟机方案（macOS 只允许在 Apple 硬件上虚拟化）。所以本套件把「编译」搬到
> 云端 macOS runner 上，Windows 只负责写代码、触发、取产物。

## 文件

```
project.yml                        XcodeGen 工程描述（工程文件由 CI 生成，不在本机维护 .pbxproj）
Sources/AppMain.swift              SwiftUI 入口
Sources/ContentView.swift          探针界面（换真实屏时替换 Sources 即可）
ExportOptions.plist                导出 ipa 的参数（signed 模式用，需替换 __TEAM_ID__）
.github/workflows/ios-cloudbuild.yml   云端构建流水线
.gitattributes                     统一 LF，避免 Windows CRLF 污染 Swift/YAML
```

## 三种构建

| 模式 | 命令 | 需要什么 | 产出 |
|---|---|---|---|
| unsigned | `gh workflow run ios-cloudbuild.yml -f mode=unsigned` | 只要一个 GitHub 仓库 | 未签名 `.ipa` + `.app` + 模拟器截图 + 构建日志 |
| signed | `gh workflow run ios-cloudbuild.yml -f mode=signed` | Apple 开发者账号 + 6 个 Secrets | 可上 TestFlight 的 `.ipa` |
| simshot | 已内置在 compile job 里 | 无 | `shots/home.png`（UI 回归基线） |

unsigned 模式的价值：**不花 Apple 账号一分钱就能验证「代码能不能编译、能不能起在模拟器里」**。
签名只是把「能编译」变成「能装到别人手机上」，两件事要分开验收。

## signed 模式需要的 Secrets

**先讲清一件事：不要把 Apple ID 的密码交给任何工具或人。**
Apple 要求所有 Apple ID 开双 2FA，且 [官方明确要求不要向他人提供密码/验证码](https://support.apple.com/102614)；
把密码塞进 CI/聊天还会让账号被风控、锁号。真正需要的是**下面这 4 类材料**（都由账号持有人在网页上自己导出一次）：

| Secret | 内容 | 怎么拿（本人在 macOS/浏览器上做一次） |
|---|---|---|
| `IOS_CERT_P12_BASE64` | 分发证书 `.p12`（含私钥） | developer.apple.com → Certificates → 新建/选中 Apple Distribution → 上传 CSR → 下载 `.cer` → 在钥匙串里与私钥合并导出 `.p12` |
| `IOS_CERT_PASSWORD` | 上面 `.p12` 的导出密码 | 导出时自定（随便一串，不是 Apple ID 密码） |
| `IOS_PROVISIONING_PROFILE_BASE64` | 描述文件 `.mobileprovision` | developer.apple.com → Profiles → App Store 类型 → 绑定 App ID + 证书 → 下载 |
| `IOS_TEAM_ID` | 10 位 Team ID | developer.apple.com → Membership |

可选（自动上传 TestFlight 用，也是 CI 里**推荐**的免 2FA 认证方式）：
`ASC_KEY_BASE64`（`.p8`）、`ASC_KEY_ID`、`ASC_ISSUER_ID` —— App Store Connect → Users and Access → Integrations。

导出材料后，在本机一条命令灌进仓库（值不回显）：

```powershell
$env:IOS_CERT_PASSWORD = '<p12 导出密码>'
tooling\ios.ps1 secrets -Repo <owner/repo> `
  -CertP12 D:\certs\dist.p12 -Profile D:\certs\app.mobileprovision -TeamId ABCDE12345
tooling\ios.ps1 secrets -Repo <owner/repo> -Check     # 只列"有/无"，不返回值
```

`secrets` 子命令的实现已在本机实测（写 4 个 secret + 校验 + 删除全通，用的是假材料）；
**带签名的构建本身未实测**——缺真实账号，workflow 里 `package-signed` 那一段按 Apple 标准手动签名流程写，
首次跑请直接看 CI 日志。签名失败 90% 是这三处：证书与描述文件不匹配、Team ID 写错、描述文件不是 App Store 类型。


## 成本

| 项 | 量级 |
|---|---|
| GitHub Actions macOS 私有库 | 免费额度 2000 分钟/月，但 macOS 按 **10x** 计入 → 实际约 200 分钟/月（一次构建 4~6 分钟 ≈ 30 次/月） |
| 公开库 | macOS runner 不计费（代码公开的前提下） |
| 自购 Mac mini | 约 ¥4.5k 一次性，回路从 5 分钟压到 1 分钟 |

持续做 iOS（每天 >5 次构建）就该买 Mac；每周几次的话云端足够。

## 换成本项目的真实代码

1. 把 `Sources/` 换成 `apps/<app>/code/ios/Sources/`（SwiftUI 源码，Windows 上直接写）。
2. `project.yml` 里改 `bundleIdPrefix` / `PRODUCT_BUNDLE_IDENTIFIER` / `deploymentTarget`。
3. 需要第三方依赖时，在 `project.yml` 加 `packages:`，或引入 `Podfile`（CocoaPods 在 CI 里跑）。
4. 首次上真机前补 `PrivacyInfo.xcprivacy`（缺了会被审核拒）。

## 已知坑

- **Xcode 版本漂移**：`macos-14` 镜像的默认 Xcode 会变。要锁版本就加 `sudo xcode-select -s /Applications/Xcode_16.2.app`，
  并用 `xcodebuild -version` 打印落进日志。
- **模拟器名字**：不要写死 `iPhone 16`，CI 里用 `xcrun simctl list devices available | grep -m1 iPhone` 取第一个可用机型。
- **CRLF**：Windows 保存的 `.swift` 若带 CRLF，Swift 编译不报错但 diff 会很脏——`.gitattributes` 已强制 LF。
- **网络**：本机 git 直连 github 会超时，需走系统代理（`tooling\ios.ps1` 会自动为子进程注入 `HTTPS_PROXY`）。
