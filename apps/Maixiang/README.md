# 脉象大全（Maixiang）

中医脉学手册：28 脉的指感、主病、证型方药与食疗，全离线，无账号。

- Bundle ID：`com.maixiang.app`
- 最低系统：iOS 16.0
- 形态：SwiftUI + XcodeGen，GitHub Actions 产出无签名 ipa（TrollStore 安装）

## 功能

| 模块 | 内容 |
|---|---|
| 把脉基础 | 四个维度、寸关尺六部、布指与举按寻、至数标尺、平脉三有、诊脉四条、三个误区、相似脉对比 |
| 脉象大全 | 28 脉分 5 组；搜索脉名/病名/症状，29 条口语别名；34 个常见病标签按 7 组组织，支持 AND 叠加 |
| 脉象详情 | 指感示意波形、古籍原文、主病与标签、证型（症状/治法/方药/组成）、食疗（食材/做法/禁忌）、相近脉跳转、危候警示 |
| 收藏 | 详情页书签，列表右上角「只看收藏」，本机 UserDefaults，上限 200 |
| 免责 | 首启全屏弹层（不可跳过）、详情页尾、关于页；危候单独红框 |

## 数据

`Maixiang/Resources/pulses.json`，v1.1：

- 28 脉 · 50 证型 · 52 条食疗 · 131 个标签
- 依据《中医诊断学》《脉经》《濒湖脉学》《素问》《伤寒论》《金匮要略》，交叉核对公开资料
- 方药只列方名与组成，不写剂量；食疗只选药食同源食材并标禁忌

## 结构

```
project.yml                     XcodeGen 工程定义（.xcodeproj 不入库）
Maixiang/App/                   入口、全局状态
Maixiang/Core/                  Models / SearchEngine / Storage
Maixiang/UI/                    Theme / Components / 各页面
Maixiang/Resources/pulses.json  数据
Packaging/entitlements.plist    TrollStore 伪签名
docs/ui-design.html             13 屏界面设计稿（平铺）
```

## 构建

GitHub Actions → **Build Maixiang** → Run workflow，产物在 Artifacts。

本地：

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project Maixiang.xcodeproj -scheme Maixiang \
  -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" ARCHS=arm64 build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/Maixiang.app Payload/
ldid -SPackaging/entitlements.plist "Payload/Maixiang.app/Maixiang" || true
zip -qry Maixiang.ipa Payload
```

## 安装

1. ipa 传到手机
2. TrollStore → `+` → 选择 ipa → 安装

> 升级请覆盖安装，不要卸载。卸载会连容器一起删除，收藏随之清空。

## 未在真机验证

- 指感波形是示意曲线，只表达快慢/强弱/浮沉/停顿，不是真实脉搏采样
- 各机型安全区与动态字号下的排版未逐一回归
- 收藏上限 200 条的截断行为未实测
