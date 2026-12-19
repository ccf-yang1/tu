# AI 聊天键盘（Jianpan）v2.2

自用 AI 聊天键盘：主 App 负责配置，键盘扩展负责在微信等 App 里生成回复 / 改写 / 翻译。模型走自备的 OpenAI 兼容接口，不登录、不订阅、无会员、无截图分析、无统计 SDK。

- Bundle ID：`com.jianpan.aikeyboard`（键盘扩展 `com.jianpan.aikeyboard.keyboard`）
- 最低系统：iOS 16.0
- 形态：SwiftUI 主 App + 自定义键盘扩展（UIKit），GitHub Actions 产出无签名 ipa（TrollStore 安装）
- App Group：`group.com.jianpan.app`（主 App 与扩展共享配置）

## v2.2 改了什么（P0 面板重做）

- **流式输出**：SSE 逐块读 + NDJSON 行协议（每行一个 JSON：`insight` / `reply`），首行先出洞察，回复边收边渲染；端点不支持 `stream` 时自动回落非流式 + 旧解析器。
- **语义拆分 & 修缓存 Bug**：`ModeConfig.scope` 把场景按「帮我回 / 帮我改 / 翻译」分开；只有「重新进入同一个 tab」才回显上次结果，点 chip / 换一批 / 重试永远发新请求（`换一批` 追加变化指令并提高 temperature）。
- **两态键盘**：顶栏（对象 · 人设 · 剪贴板读取胶囊 · AI · 收起）+ 输入助手层（最近剪贴板 / 草稿摘要 + 三个快捷入口 + 切换系统键盘）；AI 层（× + 三 tab + 人设，场景 chips + 洞察行 + 回复卡）。高度 296pt / 300pt（同一根 999 优先级约束）。
- **结果卡一触**：整张回复卡就是按钮，点一下插入 / 替换；长按「预览全文 / 复制 / 重新生成」；左滑「换一批」；插入后 toast「已插入 · 撤销」4 秒可撤销（最多 3 次）。
- **洞察行**：默认一行（建议 + 情绪），点开看 情绪 / 潜台词 / 建议；只在「帮我回」请求与展示。
- **剪贴板感知**：只轮询 `changeCount`（0.5s，不读内容、不弹窗）；有新内容时顶栏亮「新剪贴板 · 读取」胶囊，点了才读并自动按换行拆成多条；「自动读取」开关保留。
- **对象档案 + 人设**：`ObjectProfile`（名字 / 关系 / 亲密度 / 备注 / 默认人设 / 上次使用时间）；键盘顶栏胶囊打开半屏面板，选中即生效；长度 / 语气 / Emoji 收进「更多参数」。
- **选区优先写入**：`帮我改 / 翻译` 优先替换选中文本（`selectedText`），否则替换光标前草稿；`帮我回` 插入光标处。
- **错误收敛**：键盘上只显示一行用户能看懂的话 + 一个按钮；host / key 尾号等现场信息只在点「复制诊断」时进剪贴板，不直接显示。
- **主 App 收敛**：首页状态卡 + 模型（合并 API 配置与模型管理、连通性测试显示耗时）/ 我的人设 / 对象 / 模式（按功能分段）/ 高级（回复参数、模板、上下文、诊断）。
- **数据迁移**：`schemaVersion` 1 → 2：旧模型 / Key / 4 个旧模式（归入帮我改）/ 人设 / 模板全部保留，补 8 个帮我回场景、3 个翻译场景与默认对象「对方」；旧默认模板自动升级为 v2 文案。

### 还没做（下一迭代 P1）

- 九宫格 / 26 键拼音输入法内核（开源词表 + mmap 索引，见《键盘v2重构优化方案》§5.7）——本轮键盘的「输入助手层」只提供「切换系统键盘」；打地鼠式的拼音按键、候选条、用户词频留到 P1。
- 收藏 / 最近半屏列表（P2）。

## 功能

| 模块 | 内容 |
|---|---|
| 主 App | 引导、状态卡、模型、我的人设、对象、模式（按功能分段）、回复参数、提示语模板、上下文与数据、诊断、工作台（受限模式兜底） |
| 帮我回 | 最新剪贴板消息 → 点 AI / 快捷入口 → 洞察行 + 4 条回复流式出现 → 整卡点一下插入；换一批 / 左滑强制重生成 |
| 帮我改 | 选区优先，否则改草稿；场景：逻辑 / 流畅 / 格式 / 简短礼貌 / 更自然 / 更短 / 更礼貌 / 更正式 / 更有条理 / 更撩 |
| 翻译 | 源语言自动检测 → English / 日本語 / 한국어 / 繁體中文 / 中文；直译 / 自然口语 / 保留语气 |
| 对象与人设 | 对象 = 对谁聊（关系 / 亲密度 / 默认人设）；人设 = 我是谁（性格 / 示例语气）；半屏面板选中即生效 |

## 结构

```
project.yml                    XcodeGen 工程定义（.xcodeproj 不入库）
app.json                       构建元数据（product=AIKeyboard，scheme=AIKeyboard）
AIKeyboard/                    主 App 源码（SwiftUI）＋ Info.plist
KeyboardExtension/             键盘扩展源码（UIKit）＋ Info.plist
  KeyboardViewController.swift 根控制器：两态布局 / 顶栏 / 输入助手层 / AI 层 / Toast
  ClipboardWatcher.swift       changeCount 轮询 + 剪贴板多行拆分
  TextWriter.swift             选区优先写回 + 公共前缀裁剪 + 多次撤销
  AI/AICoordinator.swift       触发源语义 + 流式状态机（SSE / NDJSON / 非流式兜底）
  UI/UIFactory.swift           统一卡片 / 胶囊按钮 / 标签工具
  UI/ReplyCardView.swift       回复卡（点插入 / 长按菜单 / 左滑换一批）
  UI/PersonaSheetController.swift 对象与人设半屏面板
Shared/                        两端共用
  Models.swift                 AppConfig v2 / ModeScope / ObjectProfile / AnalysisInsight / ReplyResult / 预设场景
  ConfigStore.swift            App Group 配置 + v1→v2 迁移 + 当前对象
  ChatStream.swift             SSE 流式客户端
  NDJSONParser.swift           NDJSON 行缓冲解析 + 结束回落
  PromptBuilder.swift          按 tab 选模板 / 注入洞察与 NDJSON 输出规则 / 换一批指令
  APIClient.swift              非流式请求（流式不兼容兜底 + 主 App 测试）
  ResponseParser.swift         旧 JSON 数组 / 纯文本解析（NDJSON 解析失败时兜底）
  SharedResults.swift          主 App 工作台 → 键盘（含 insight）
Packaging/entitlements.plist               主 App 的 ldid entitlements（含 App Group）
Packaging/KeyboardExtension.entitlements   键盘扩展的 ldid entitlements（含 App Group）
docs/需求草稿.md                最初的交互草稿（v1 语义，部分已被 v2 取代）
docs/ui-design.html            初版界面设计稿
```

## 安装与启用

1. 安装 ipa 后打开主 App，按引导填写 Base URL / API Key / 模型名，点「测试」看耗时确认连通。
2. 设置 → 通用 → 键盘 → 键盘 → 添加新键盘 → AI 聊天键盘，并开启「允许完全访问」（联网、读剪贴板必须）。
3. 在微信输入框切到本键盘：复制对方消息后点「AI」→ 点卡片插入；需要打字时点「切换系统键盘」，打完再切回。

## 已知限制

- `documentContextBeforeInput` 在微信里返回长度有限；`selectedText` 也可能为空——选区为空时退回草稿，空时引导复制消息。
- 上下文、结果、剪贴板只在键盘扩展进程内存中，不落盘；切走后不保留历史（收藏 / 最近在 P2）。
- App Group 依赖 TrollStore 下 ldid 写入的 entitlements；若键盘读不到主 App 设置，先检查两个二进制的 entitlements。受限模式下键盘只读展示主 App 工作台生成的结果。
- 流式依赖 OpenAI 兼容端点的 SSE；不支持时自动回退非流式（多等一会儿，但行为与旧版一致）。

## 构建入口

GitHub Actions → **Build Jianpan**（workflow_dispatch），产物 artifact `Jianpan-ipa`（内含 `AIKeyboard.ipa`）。
