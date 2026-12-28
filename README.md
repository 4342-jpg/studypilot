# StudyPilot iOS — 无需 Mac 的构建与 iPhone 安装

原始 Starter Kit（Swift 源码 + ReplayKit 广播扩展 + 785 道题库）已改造成一个可直接在
**Windows + GitHub Actions 免费 macOS runner** 上编译、并在 **iPhone 上侧载安装** 的工程。

## 原理

```
Windows 写代码 ──push──▶ GitHub Actions (macos-latest, 免费额度内)
                              │  xcodegen 生成 StudyPilot.xcodeproj
                              │  xcodebuild 编译（不签名）
                              ▼
                        StudyPilot-unsigned.ipa（产物，14 天有效）
                              │ 浏览器下载到 Windows
                              ▼
Windows + Sideloadly ──USB/Wi-Fi──▶ 你的 iPhone
                              │  用你的 Apple ID 重签名（免费账号 7 天有效）
                              ▼
                    StudyPilot.app + PlugIns/StudyPilotBroadcast.appex
```

不需要任何 Mac：Xcode 编译由 GitHub 的 macOS runner 完成，Windows 端只做重签名和安装。

## 相对原始 Starter Kit 改了什么

| 文件 | 改动 | 原因 |
|---|---|---|
| `App/StudyPilotApp.swift` | 新增 `@main` 入口 | 原包没有 App 入口，补上才能编译 |
| `App/ContentView.swift` | 广播按钮改为自动发现内嵌扩展；显示题库来源 | 免费签名下 App Group 不可用 |
| `App/NotificationManager.swift` | 题库加载不再依赖 App Group | 同上 |
| `BroadcastExtension/SampleHandler.swift` | 题库从扩展自己的 Bundle 读取；去重状态改用 `UserDefaults.standard` | 扩展读不到 App 的 App Group 容器 |
| `Shared/StudyPilotConfig.swift` | `appGroupID` 默认留空；新增扩展 ID 自动发现 | 免费 Apple ID 不支持 App Groups 能力 |
| `Shared/QuizModels.swift` | `QuizBankStore.load()`：有 App Group 用共享文件，否则读 Bundle 内置题库 | 两种模式都兼容 |
| `Shared/QuizMatcher.swift` | 原样保留 | — |
| `Resources/quizbank.json` | 原样保留（785 题） | — |
| `project.yml` | 新增(XcodeGen)：主 App + Broadcast Extension 两个 Target | 云端自动生成 `.xcodeproj` |
| `.github/workflows/build-ipa.yml` | 新增：push 即编译并上传未签名 IPA | 不需要 Mac |
| `Scripts/build-ios.sh` | 重写：生成工程 → 编译 → 校验产物 → 打包 IPA | 同上 |
| `Scripts/sideload.py` | 新增：Windows 端调用 Sideloadly 安装 | 取代手动拖拽 |

## 在 Windows 上要做的事

### 1. 把代码推到 GitHub 并触发构建（一次性）

1. 安装 Git（或直接用 GitHub Desktop；本机已有 GitHub Desktop 自带的 git）。
2. 在 GitHub 建一个空仓库（Public 或 Private 都行；Actions 免费额度对 Public 不限分钟数）。
3. 在本目录执行：

```powershell
git init -b main
git add .
git commit -m "StudyPilot: buildable without Mac"
git remote add origin https://github.com/<你的账号>/studypilot.git
git push -u origin main
```

也可以用 GitHub Desktop 的 "Publish repository"，把 Private 的勾去掉（Public 更省额度）。

4. 推送后打开仓库 → **Actions** → 工作流 `Build unsigned iOS IPA` → 最近一次运行 → 底部
   Artifacts → 下载 **StudyPilot-unsigned-ipa**，解压得到 `StudyPilot-unsigned.ipa`。

### 2. 准备机器和 iPhone（一次性）

**Windows 端：**

- 安装 Sideloadly：`winget install iOSGods.Sideloadly`（或从 https://sideloadly.io 下载）。
  - 若 winget 报“安装程序哈希不匹配”，是上游更新了安装包而 winget 清单未同步，改用官网下载即可。
- 安装 Apple 官方 **web 版 iTunes**（提供 Apple Mobile Device 驱动）：
  `winget install Apple.iTunes`，需要管理员确认；如果你没有管理员权限，请自己双击安装。
  - Sideloadly 要求的是 Apple 官网的 iTunes 安装包，**不要用 Microsoft Store 版**。
- 用 USB 连接 iPhone，在手机上点“信任此电脑”，然后打开一次 iTunes 确认设备能识别。

**iPhone 端：**

- 设置 → 隐私与安全性 → 开发者模式 → 打开，重启并确认（iOS 16+ 必需）。
- 先点任意一个“免费 Apple ID 侧载"过的应用，首次打开若提示"不受信任的开发者"：
  设置 → 通用 → VPN与设备管理 → 信任你的 Apple ID 证书。
- 免费 Apple ID 的限制：每个开发者证书 7 天有效；同时最多 3 个侧载应用；7 天内最多
  新建 10 个 App ID（本 App 含扩展，会用掉 2 个）。

### 3. 安装

```powershell
python Scripts\sideload.py .\build\StudyPilot-unsigned.ipa
```

脚本会启动 Sideloadly 并传入 IPA；在窗口里填你的 Apple ID（免费账号即可），
勾选 **Automatic app refreshing**，点 **Start**。首次会要求密码和双重认证验证码。

安装完成后，主屏出现 **StudyPilot**，打开后应看到：
- 题库：785 道
- 扩展：com.studypilot.app.StudyPilot.BroadcastUpload
- 点“开始屏幕广播”→ 选 StudyPilotBroadcast → 切到题目页面

### 4. 之后更新版本

改完代码 push → 等 GitHub Actions 跑完 → 下载新 IPA → 再跑一次 `sideload.py`。
用同一个 Apple ID、同一个 Bundle ID 覆盖安装，进度不会丢。

### 5. 不想 7 天续签一次

Sideloadly 的 **Automatic app refreshing** 会由后台 Daemon 在 IPA 快过期时自动重签，
前提是电脑能通过 USB 或 Wi-Fi 连到手机。长期用建议开着电脑、或把笔记本放在同一局域网。

## 云端构建的细节与限制

- `project.yml` 里的 Bundle ID 是占位值 `com.studypilot.app.StudyPilot` 和
  `com.studypilot.app.StudyPilot.BroadcastUpload`。侧载时 Sideloadly 会用你的 Apple ID
  重新签名并生成对应的 App ID / 描述文件，**不需要**你在 Apple 开发者后台先创建它们。
  主 App 会自动从 `PlugIns/` 目录发现扩展的真实 Bundle ID，所以即使被改写也能工作。
- 免费 Apple ID **不支持 App Groups**，所以题库随两个 Target 的 Bundle 各带一份
  （IPA 因此多 ~1.5 MB），扩展从自己的 Bundle 读取题库，不依赖共享容器。
- 未签名 IPA 只包含 arm64 设备版本，没有模拟器版本。
- 构建产物只保留 14 天（工作流里 `retention-days: 14`），过期重新 push 一次即可。
- 公开仓库的 Actions 分钟数不限额；私有仓库每月有 2,000 分钟免费额度，macOS runner
  按 10 倍计费（约 200 分钟/月），一次构建约 3–5 分钟。

## 验证状态（如实说明）

- 工程配置 `project.yml` / 工作流 YAML 已做过语法校验。
- **GitHub Actions 已实际编译成功**（2026-12-28，run 52315995253，macos-latest，7 个步骤全绿）。
  产物 `StudyPilot-unsigned.ipa` 已下载到本地 `build/`：主 App + `PlugIns/StudyPilotBroadcast.appex`
  结构正确，两个 Info.plist 的 Bundle ID、扩展点、principal class 均已核对。
- 还没有在你的 iPhone 上实际安装，也没有真机测试 ReplayKit 广播与 OCR。
- Sideloadly 对 ReplayKit 广播扩展的签名与安装属于“按文档推断”，装完后看
  主界面是否显示“扩展：...”即可确认扩展是否就位。
- 本地 Windows 缺少 Apple 的 `usbmuxd`（iTunes 安装需要管理员权限），目前无法从这台机器
  USB 侧载；装好 Apple 官方 web 版 iTunes + Sideloadly 后即可。

## 常见问题

**首页显示“App 里没有找到 quizbank.json”**  
→ 资源没进 Bundle。检查 `project.yml` 中 `Resources/quizbank.json` 的 `buildPhase: resources`。

**首页显示“未发现广播扩展”**  
→ `StudyPilot.app/PlugIns/StudyPilotBroadcast.appex` 没被安装。看 Sideloadly 是否勾了移除扩展，或看安装日志。

**广播列表里没有 StudyPilotBroadcast**  
→ 先确认上一条；再确认手机已重启过（安装扩展后需要系统重新扫描），以及开发者模式下已信任证书。

**GitHub Actions 构建失败**  
→ 打开失败步骤的日志。最常见是 XcodeGen 版本差异或 `xcodebuild` 的 Swift 并发报错；
  把日志发我即可修。

**`winget install iOSGods.Sideloadly` 失败**  
→ 本地校验发现官网当前安装包 SHA256 与 winget 清单不一致（上游已更新）。从
  https://sideloadly.io/ 下载安装即可。

## 目录

```
StudyPilot-iOS/
├── App/                      主 App：入口、界面、通知权限
├── BroadcastExtension/       ReplayKit 广播扩展（OCR + 匹配 + 本地通知）
├── Shared/                   两个 Target 共用的模型、匹配器、配置
├── Resources/quizbank.json   785 道题库（两个 Target 各带一份）
├── project.yml               XcodeGen 工程定义
├── Scripts/build-ios.sh      macOS runner 上的构建脚本
├── Scripts/sideload.py       Windows 端 Sideloadly 启动器
├── Scripts/SideloadlySetup64.exe  （从官网下载的安装包，可删）
└── .github/workflows/build-ipa.yml
```
