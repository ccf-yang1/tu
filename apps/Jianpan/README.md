# AI 聊天键盘（Jianpan）

自用 AI 聊天键盘：主 App 负责配置，键盘扩展负责在微信等 App 里生成回复 / 改写 / 翻译。模型走自备的 OpenAI 兼容接口，不登录、不订阅。

- Bundle ID：`com.jianpan.aikeyboard`（键盘扩展 `com.jianpan.aikeyboard.keyboard`）
- 最低系统：iOS 16.0
- 形态：SwiftUI 主 App + 自定义键盘扩展（UIKit），GitHub Actions 产出无签名 ipa（TrollStore 安装）
- App Group：`group.com.jianpan.app`（主 App 与扩展共享配置）

## 功能

| 模块 | 内容 |
|---|---|
| 主 App | 引导页、API 配置、模型配置、提示语模板、模式配置、回复配置、人设管理、上下文与数据 |
| 帮我回 | 自动读取剪贴板最近一条（可再读多条组成上下文），点模式按钮即发给模型，出 4 条候选，点选插入输入框 |
| 帮我改 | 读取输入框草稿，按模式改写，预览后应用到输入框，支持一次撤销 |
| 翻译 | 源语言 → 目标语言，翻译 + 改写开关，输出多条候选 |
| 人设与参数 | 人设/关系/亲密度/长度/语气/Emoji 滑杆，键盘顶部「人设 · 当前人设 ›」随时切换 |

## 结构

```
project.yml                    XcodeGen 工程定义（.xcodeproj 不入库）
app.json                       构建元数据（product=AIKeyboard，scheme=AIKeyboard）
AIKeyboard/                    主 App 源码（SwiftUI）＋ Info.plist
KeyboardExtension/             键盘扩展源码（UIKit）＋ Info.plist
Shared/                        两端共用：Models / ConfigStore / PromptBuilder / APIClient / ResponseParser
Packaging/entitlements.plist               主 App 的 ldid entitlements（含 App Group）
Packaging/KeyboardExtension.entitlements   键盘扩展的 ldid entitlements（含 App Group）
docs/ui-design.html            界面设计稿（全部页面平铺）
docs/需求草稿.md                需求与交互逻辑
```

## 安装与启用

1. 安装 ipa 后打开主 App，填 API Base URL / Key / 模型名并测试连通性。
2. 设置 → 通用 → 键盘 → 键盘 → 添加新键盘 → AI 聊天键盘，并开启「允许完全访问」（联网、读剪贴板必须）。
3. 在微信输入框切到本键盘使用。

## 已知限制

- `documentContextBeforeInput` 在微信里返回长度有限；输入框替换依赖 `UITextDocumentProxy`，需真机验证。
- 上下文、结果、剪贴板只在键盘扩展进程内存中，不落盘。
- App Group 依赖 TrollStore 下 ldid 写入的 entitlements；若键盘读不到主 App 设置，先检查两个二进制的 entitlements。

## 构建入口

GitHub Actions → **Build Jianpan**，产物 artifact `Jianpan-ipa`（内含 `AIKeyboard.ipa`）。
