# 兜风

兜风 —— 用 XcodeGen 描述工程，GitHub Actions 产出无签名 ipa（TrollStore 安装）。

## 结构

```
project.yml                 工程定义，.xcodeproj 不入库
JoyRide/App                  入口与全局状态
JoyRide/Core                 磁盘、加密、业务逻辑（尽量不依赖 UIKit）
JoyRide/UI                   一屏一文件
Packaging/entitlements.plist TrollStore 伪签名
docs/兜风-需求说明.md        需求与决策
docs/兜风-界面设计稿.html    可点界面原型（离线打开）
```

## 本地构建

```bash
brew install xcodegen
xcodegen generate
open JoyRide.xcodeproj
```

## 自动出包

Actions → 左侧选 **Build JoyRide** → Run workflow → 选分支 → 运行。
完成后在该 run 页面底部下载 Artifacts 里的 `JoyRide-ipa`。

命令行触发并自动取回：

```bash
python3 ~/.codebuddy/skills/ios-app-pipeline/scripts/push_build.py \
  --app JoyRide --dir apps/JoyRide --wait
```

## 安装

1. ipa 传到手机
2. TrollStore → `+` → 选择 ipa → 安装
3. 首次打开按引导初始化

> **升级必须覆盖安装，不要卸载。** 卸载会连容器一起删，数据不可恢复。
