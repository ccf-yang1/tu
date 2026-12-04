# InferFlux

InferFlux —— 用 XcodeGen 描述工程，GitHub Actions 产出无签名 ipa（TrollStore 安装）。

## 结构

```
project.yml                 工程定义，.xcodeproj 不入库
InferFlux/App                  入口与全局状态
InferFlux/Core                 磁盘、加密、业务逻辑（尽量不依赖 UIKit）
InferFlux/UI                   一屏一文件
Packaging/entitlements.plist TrollStore 伪签名
docs/ui-design.html         界面设计稿
```

## 本地构建

```bash
brew install xcodegen
xcodegen generate
open InferFlux.xcodeproj
```

## 自动出包

推送到 `main` 触发 `.github/workflows/build-ipa.yml`，产物在 Actions 的 Artifacts 里。

手动构建：

```bash
xcodebuild -project InferFlux.xcodeproj -scheme InferFlux \
  -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" ARCHS=arm64 build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/InferFlux.app Payload/
ldid -SPackaging/entitlements.plist "Payload/InferFlux.app/InferFlux" || true
zip -qry InferFlux.ipa Payload
```

## 安装

1. ipa 传到手机
2. TrollStore → `+` → 选择 ipa → 安装
3. 首次打开按引导初始化

> **升级必须覆盖安装，不要卸载。** 卸载会连容器一起删，数据不可恢复。
