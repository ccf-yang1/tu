# 自用 iOS App 仓库

一个仓库放多个 App。每个 App 一个目录，**手动触发**只构建指定的那个，互不影响。

所有产物都是未签名 `.ipa`，用 TrollStore 安装。

## 应用

<!-- apps:table -->
| App | 说明 | Bundle ID | 最低系统 | 构建入口 |
|---|---|---|---|---|
| [PrivateVault](apps/PrivateVault/README.md) | 本地加密的私密相册 | `com.privatevault.app` | iOS 16.0 | Actions → **Build PrivateVault** |
| [GitDesk](apps/GitDesk/README.md) | 管 GitHub 账号、仓库与令牌 | `com.gitdesk.app` | iOS 16.0 | Actions → **Build GitDesk** |
| [PrepList](apps/PrepList/README.md) | 孕育清单 | `com.preplist.app` | iOS 16.0 | Actions → **Build PrepList** |
| [InferFlux](apps/InferFlux/README.md) | InferFlux | `com.inferflux.app` | iOS 16.0 | Actions → **Build InferFlux** |
| [Zeming](apps/Zeming/README.md) | 择名 | `com.zeming.app` | iOS 16.0 | Actions → **Build Zeming** |

## 目录结构

```
apps/
  <AppName>/
    app.json               元数据（显示名 / bundle id / 最低系统 / scheme）
    project.yml            XcodeGen 工程定义（.xcodeproj 不入库）
    Packaging/             entitlements
    <AppName>/             App / Core / UI / Resources
    docs/                  界面设计稿
    README.md
.github/workflows/
  _build-ios-app.yml       公共构建流程（workflow_call，不要手动跑）
  build-<AppName>.yml      每个 App 一个入口，9 行
  probe.yml                runner 可用性探针
skills/
  ios-app-pipeline/        「想法 → ipa」全流程技能，本仓库各 App 的生产工具
  package.sh               把技能打成 dist/<name>.skill
```

## 技能

`skills/` 下是本仓库自用的 WorkBuddy / CodeBuddy 技能，安装与打包方式见 [skills/README.md](skills/README.md)。

最核心的是 `ios-app-pipeline`：需求梳理 → 单文件 HTML 设计稿 → SwiftUI + XcodeGen 工程 → GitHub Actions 无签名出包 → 下载校验。本仓库里 PrivateVault、GitDesk、PrepList、InferFlux、Zeming 都是照这条流水线做出来的。

## 构建某一个 App

**方式一：网页手动触发（推荐）**

Actions → 左侧选 `Build <AppName>` → `Run workflow` → 选分支 → 运行。
完成后在该次 run 页面底部下载 `Artifacts` 里的 `<AppName>-ipa`。

**方式二：命令行触发并自动取回**

```bash
python3 ~/.codebuddy/skills/ios-app-pipeline/scripts/push_build.py \
  --app PrivateVault --dir apps/PrivateVault --wait
```

会自动推送、按本次 commit 找到对应 run、失败拉日志、成功下载到 `dist/PrivateVault/` 并校验。

**方式三：本地构建**

```bash
cd apps/PrivateVault
brew install xcodegen
xcodegen generate
xcodebuild -project PrivateVault.xcodeproj -scheme PrivateVault \
  -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" ARCHS=arm64 build
```

## 新增一个 App

1. `apps/` 下建目录，放入 `project.yml`、`app.json`、`Packaging/entitlements.plist` 和源码
   （或直接用 `ios-app-pipeline` 技能的 `bootstrap_ios_project.py --monorepo`）
2. 复制 `.github/workflows/build-PrivateVault.yml` 为 `build-<新名字>.yml`，把两处 `PrivateVault` 改成新名字
3. 在本文件的表格里加一行
4. 推上去，手动触发一次 `Build <新名字>`

不需要动 `_build-ios-app.yml`，它是所有 App 共用的。

## 安装（TrollStore）

1. 把 `.ipa` 传到手机
2. TrollStore → `+` → Install IPA File
3. 首次打开按引导初始化

> **升级必须覆盖安装，不要卸载。** TrollStore 卸载会连同 App 容器一起删除，数据不可恢复。
