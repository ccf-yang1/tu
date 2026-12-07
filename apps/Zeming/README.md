# 择名

择名 —— 用 XcodeGen 描述工程，GitHub Actions 产出无签名 ipa（TrollStore 安装）。

## 结构

```
project.yml                 工程定义，.xcodeproj 不入库
Zeming/App                  入口与全局状态
Zeming/Core                 业务逻辑：排盘、名字库、大模型请求（尽量不依赖 UIKit）
Zeming/UI                   一屏一文件
Packaging/entitlements.plist TrollStore 伪签名
docs/ui-design.html         界面设计稿
```

## 本地构建

```bash
brew install xcodegen
xcodegen generate
open Zeming.xcodeproj
```

## 自动出包

手动触发 `.github/workflows/build-Zeming.yml`，产物在 Actions 的 Artifacts 里。

## AI 取名

设置 → 大模型 API 配置：默认 MiniMax（`https://api.minimaxi.com/v1`，`MiniMax-M3.1-Flash`，OpenAI 兼容 `/v1/chat/completions`），填 Token 即可；也可换成任意 OpenAI 兼容接口。地址只填到 `/v1` 会自动补全，误填 `http://` 会按 https 处理。点「模型」会 `GET /v1/models` 拉列表（可搜索、可手填），请求超时可选 1/2/3/5/10 分钟，默认 3 分钟；最大输出 8k/16k/32k/64k（默认 16k），思考档位 low/medium/high/max（默认 low，仅 M3.1 系列生效）。M3.1-Flash 的思考关不掉且计入 max_tokens，档位太高会把预算烧在思考上、content 为空。设置 → 提示词模版：预置完整起名逻辑，支持 `{{surname}}` / `{{bazi}}` / `{{direction}}` 等占位符，可自行改写。

首页「AI 取名」点开后先选**现在**还是**指定时间**：现在取按下开始那一秒（精确到秒）；指定时间可填 2019–2036 年任意时分，统一按北京时间（UTC+8）解释。弹层实时排出四柱、日主强弱、宜补与真太阳时，并记住上次的选择。排盘先在预产期 44 天的数据表里找 10 分钟格，找不到就用本机万年历现算四柱（日柱儒略日、月柱查 2019–2036 节气表、时柱五鼠遁，真太阳时近似公式）。模型返回 JSON 后渲染成面板；收藏时整份结果连同时刻一起存（`momentKind` 区分现在/指定，老收藏也能解码）。获取中可一键「复制提示词」（已填好这一刻的八字、姓氏）；返回不是 JSON 时，失败页把模型原话摊在日志框里，可滚动、可复制。`-probe bazi` 对 6 个已知时刻自检排盘，`-probe aitime` / `-probe aitimefixed` / `-probe ailog` / `-probe aimodels` 用来截图这些界面。

手动构建：

```bash
xcodebuild -project Zeming.xcodeproj -scheme Zeming \
  -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" ARCHS=arm64 build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/Zeming.app Payload/
ldid -SPackaging/entitlements.plist "Payload/Zeming.app/Zeming" || true
zip -qry Zeming.ipa Payload
```

## 安装

1. ipa 传到手机
2. TrollStore → `+` → 选择 ipa → 安装
3. 首次打开按引导初始化

> **升级必须覆盖安装，不要卸载。** 卸载会连容器一起删，数据不可恢复。
