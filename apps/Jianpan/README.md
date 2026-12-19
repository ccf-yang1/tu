# AI 聊天键盘（Jianpan）v2.6

自用 AI 聊天键盘：主 App 负责配置，键盘扩展本身是一把可日常使用的九宫格 / 26 键拼音键盘，同时带「帮我回 / 帮我改 / 翻译」三个 AI 功能。模型走自备的 OpenAI 兼容接口，不登录、不订阅、无会员、无截图分析、无统计 SDK。

- Bundle ID：`com.jianpan.aikeyboard`（键盘扩展 `com.jianpan.aikeyboard.keyboard`）
- 最低系统：iOS 16.0
- 形态：SwiftUI 主 App + 自定义键盘扩展（UIKit），GitHub Actions 产出无签名 ipa（TrollStore 安装）
- App Group：`group.com.jianpan.app`（主 App 与扩展共享配置、输入法用户词频）

## v2.6 改了什么

### 1. 输入 / 选区展示区更大
- AI 面板整体加高（300 → 356pt）；「待处理」卡片里的输入框草稿、选区文字改为固定高度（150pt）只读文本区，可滚动查看全文，不再只显示 2 行；
- 剪贴板消息展示区加高到 92pt 且可滚动；纯文本兜底编辑区加高到 132pt。

### 2. 默认 AI 面板 + 顶栏重排
- 键盘默认进入 AI 面板；左侧原 `×` 改为「键盘」，点一下回到九宫格正常打字。
- 顶栏按使用频率分级：模式切换（帮我回 / 帮我改 / 翻译）最高最宽占满剩余空间；「切换」（对象与人设）只显示二字、宽度收紧；「键盘」中等；「清空」最小最矮。
- 「切换」打开的对象与人设面板不变。

### 3. 改写 / 翻译处理输入框全部文字
- 去掉草稿按 `maxInputChars` 截取末尾的逻辑，也去掉写回时的后缀截断：输入框里有多少字就全部参与改写 / 翻译、全部替换；
- 设置页移除「最大读取字数」步进器，改为说明文字。

## v2.5 改了什么

### 1. 打字稳定性（卡顿 / 无候选）
- 拼音引擎加入候选结果缓存 + 前缀查表缓存；九宫格状态展开严格限流（每槽 ≤24、处理时收敛到前 6），长串不会指数膨胀；
- 新增「整句切词」候选（按音节序列做词级 DP），长拼音/长数字不再出现「无候选」：`nihaoma → 你好吗`、`woaini → 我爱你`、`644264426` 出整句候选；
- 组合串上限（九宫格 32 键 / 26 键 48 字母），超出提示先选候选；流式输出 UI 刷新合并到约 8fps，`done/failed` 立即刷新，避免逐 token 重建界面把主线程拖死。

### 2. 九宫格按钮
- 第 2 行左侧 `#@¥` 改为「清空」：直接清空输入框内容（选区 + 光标前后文本，上限 4000 字）；第 1 行 `123` 仍进数字符号页。
- 数字符号页改 4 列等宽网格：`1 2 3 ⌫(跨两行) / 4 5 6 / 7 8 9 ， / 返回 0 空格 换行`，各行对齐不再压缩第一行。

### 3. AI 交互
- 点「AI」只打开面板，不再自动发请求；只有点「开始生成」（或重试/换一批）才请求模型；去掉「进入帮我回自动生成」设置开关。
- AI 顶栏（帮我回 / 帮我改 / 翻译 那一行）加高到 44pt；左侧 `×` 退出按钮收窄，右侧新增「清空」按钮清空输入框内容。

## v2.4 改了什么

### 1. 九宫格按参考图重排（5 列 4 行）
- 5 列网格：`123 / ， / ABC / DEF / ⌫`、`#@¥ / GHI / JKL / MNO / 中/英`、`ABC / PQRS / TUV / WXYZ / 发送(跨两行)`、`◎ / 选拼音 / 空格(跨两列)`。
- 字母键改为大字显示 `ABC`（不再数字大、字母小）；标点键只保留逗号 `，`（长按仍可选其他标点）；不显示表情键。
- 「发送」键随宿主输入框的 `returnKeyType` 显示「发送」或「换行」（聊天框蓝色发送键，普通输入框为换行）。
- 候选条 34pt 白底卡片，5 个候选一页；9 键「选拼音」可按拼音切分过滤候选（如 64426 → ni'hao / mi'gao …）。
- 9 键左下 `ABC` 切 26 键拼音，26 键底行 `九宫` 切回；`中/英` 切换英文 QWERTY；`◎` 轻点切换输入法 / 长按系统输入法列表。

### 2. 顶栏入口合并
- 打字态顶栏的「对象 · xx」与「人设 · xx」两个入口合并为一个胶囊（同时显示 `对象名 · 人设名`），点开仍是同一个「对象与人设」面板。

### 3. 默认多条回复（4 条）
- 输出协议改成明确要求逐行输出 `N` 条 `reply`，禁止只给 1 条或把多条塞进同一个 `text`；解析端再做一次规整：去掉条目编号、把单条里的多行拆成独立卡片；旧配置里 <3 的条数自动修回 4（UI 可调 3–5 条）。

### 4. 帮我改长文本可滚动
- AI 结果区改为持久化 `UIScrollView`：流式刷新不再重建滚动视图、保留滚动位置，长回复可上下滚动看到全部行；
- 模型未按 JSON 返回时的纯文本编辑区改为独立滚动（外层滚动禁用以避免嵌套抢手势），并加高编辑区。

### 5. 键盘样式参考逆向 IPA
- 键盘底改为淡紫蓝渐变（深色自动切暗色渐变），按键为白色圆角块 + 轻阴影，功能键浅灰蓝，发送键蓝色；
- 顶栏胶囊白底细阴影，AI 按钮主色填充，分段控件蓝底白字。

## v2.3 改了什么

### 1. 去掉「模式」，只留人设
- 原来的「模式 / 场景芯片」与「人设」重复：现在只有**人设**（风格 + 身份 + 示例语气），每个功能的任务说明内置在程序里（`TabTask`），不再有场景芯片和「模式」页。
- 人设可以单独绑定模型（`Persona.modelID`，默认跟随全局默认模型）。
- 数据迁移：`schemaVersion` 2 → 3，旧人设 / 对象 / 模型 / 模板全部保留；模板变量 `{{mode_prompt}}` 自动改名为 `{{task_prompt}}`（旧变量名仍兼容）。

### 2. 主 App 只留设置
- 去掉「工作台」Tab 和页面；主 App 打开就是设置页（状态卡 + 模型 / 我的人设 / 对象 + 高级）。
- 键盘在未开启「允许完全访问」时不再依赖工作台兜底：**打字功能照常可用**，AI 面板提示去开权限 / 看诊断。

### 3. 输入语义彻底分开
| 功能 | 输入来源 | 输出回写 |
|---|---|---|
| 帮我回 | **只处理复制的消息**（剪贴板，多行自动拆成上下文；最后一条是回复对象） | 插入光标处（可设「替换输入框」） |
| 帮我改 | **只处理输入框内容**（选区优先，其次光标前草稿） | 替换选区 / 草稿 |
| 翻译 | **只处理输入框内容**（选区优先，其次光标前草稿） | 替换选区 / 草稿 |

AI 面板顶部有「输入来源」卡片，直接显示当前要处理的是哪条剪贴板消息 / 哪段输入框内容，空的时候给出对应提示。

### 4. P1 九宫格 / 26 键拼音输入法内核
- **两套键盘**：九宫格（T9）与 26 键（Qwerty），中文 / 英文 / 数字符号页切换；高度 300pt。
- **词库**：开源数据（MIT）构建：`mozillazg/pinyin-data`（单字读音）+ `mozillazg/phrase-pinyin-data`（词组读音，large_pinyin）+ `fxsjy/jieba`（词频）。`tools/build_ime_dict.py` 生成 4 个二进制打进扩展包（合计约 5.5MB）：
  - `ime_words.bin` 10 万词组（按 flat 拼音 → 带 `'` 拼音 → 词频降序）
  - `ime_words.idx` 开放寻址 hash 索引（pinyin → 连续词条）
  - `ime_single.bin` 419 个合法音节 × 常用单字（按字频降序）
  - `ime_prefix.bin` 1~3 字母短前缀 Top 词表
- **引擎**：`PinyinEngine` 做音节切分（DP，按音节权重减切分惩罚）、9 键数字串 → 合法音节序列展开（尾部未完成音节按字母前缀补全）、前缀补全；候选按词频 + 用户词频排序；查表 < 2ms。
- **交互**：
  - 九宫格：2–9 字母键（长按无）、左列 `，。!`（长按选标点）、`123`（数字符号页）、`中/英`（英文模式内 0.26s 连点两下 = 大写锁定）；右列 `⌫`（长按连删 0.08s/次）；底行 `◎`（轻点切输入法，长按系统输入法列表）、空格（上屏首候选）、换行。
  - 26 键：三行字母 + 底行 `123 / ◎ / ，。 / 空格 / 换行`；候选条最前面有「原串」格子，点一下直接上屏字母。
  - 候选条：点选上屏、长按降权、超过 6 个显示页码可点翻页；组合串显示在候选条左侧（9 键显示首候选拼音）。
  - 不调用 `setMarkedText`：拼音串只在自己的候选条里，候选上屏走 `insertText`，不和宿主输入框打架。
- **用户词频**：选过的词提升排序、长按候选降权；App Group 里存最多 2000 条（1.5s 防抖落盘）。

### 沿用 v2.2（P0）
- SSE 流式 + NDJSON 逐行解析（`insight` / `reply`）；端点不支持 stream 自动回退非流式 + 旧解析器。
- 触发语义：只有「重新进入同一 tab」3 分钟内且输入/人设/对象未变才回显；`换一批` / 重试 / 点击永远发新请求。
- 剪贴板只轮询 `changeCount`，点胶囊才读内容，按换行 / 时间戳拆分。
- 选区优先写入 + 公共前缀裁剪 + 多次撤销（栈深 3）。
- 回复卡一触插入 / 替换；长按菜单；左滑「换一批」；洞察行点开看情绪 / 潜台词 / 建议。
- 错误收敛为一行用户可懂文案；诊断字段只在「复制诊断」时写入剪贴板。

### 还没做（P2）
- 收藏 / 最近回复半屏列表。
- 词库联网更新、手写 / 语音、表情面板。

## 功能

| 模块 | 内容 |
|---|---|
| 主 App（只留设置） | 引导、状态卡（键盘已启用 / 完全访问 / 模型）、模型（增删改 / 默认 / 连通性测试）、我的人设（含绑定模型）、对象、高级（回复参数、提示语模板、上下文与数据、键盘诊断） |
| 键盘 · 打字态 | 顶栏（对象·人设合并入口 · 剪贴板读取胶囊 · AI · 收起）+ 候选条 + 九宫格(5 列) / 26 键 / 数字符号页 |
| 键盘 · AI 态 | 顶栏（× · 帮我回 / 帮我改 / 翻译 分段 · 人设）+ 输入来源卡 + 洞察 + 回复卡 / 换一批 / 继续打字 |
| 帮我回 | 只处理剪贴板复制的消息（最后一条为回复对象，其余为上下文） |
| 帮我改 / 翻译 | 只处理输入框内容（选区优先，其次草稿）；翻译目标 English / 日本語 / 한국어 / 繁體中文 / 中文 |
| 对象与人设 | 对象 = 对谁聊（关系 / 亲密度 / 默认人设）；人设 = 我是谁（风格 / 示例语气 / 绑定模型）；半屏面板选中即生效 |

## 结构

```
project.yml                    XcodeGen 工程定义（.xcodeproj 不入库；词库 Resources 走 resources 构建阶段）
app.json                       构建元数据（product=AIKeyboard，scheme=AIKeyboard）
AIKeyboard/                    主 App 源码（SwiftUI）＋ Info.plist
  AIKeyboardApp.swift          RootView：引导 / 设置（无 TabView）
  Views/SettingsHomeView.swift 唯一的设置首页
  Views/ConfigViews.swift      ModelsView + ModelEditorView
  Views/PersonasView.swift     PersonasView + PersonaEditorView（含绑定模型）
  Views/ObjectsView.swift      ObjectsView + ObjectEditorView
  Views/ReplyConfigView.swift  回复参数
  Views/PromptTemplatesView.swift 提示语模板
  Views/ContextDataView.swift  上下文与数据
  Views/DiagnosticsView.swift  键盘诊断（只读）
KeyboardExtension/             键盘扩展源码（UIKit）＋ Info.plist
  KeyboardViewController.swift 根控制器：两态布局 / 顶栏 / 打字态（IME 键盘）/ AI 态 / Toast
  IME/DictStore.swift          mmap 词库（words / idx / single / prefix）
  IME/T9Mapper.swift           数字 ↔ 拼音字母映射
  IME/PinyinEngine.swift       音节切分、9 键展开、前缀补全、打分、用户词频
  IME/IMEState.swift           组合串 / 候选 / 翻页 / 中英 / 符号页状态
  IME/IMEViews.swift           候选条 + 九宫格 + 26 键 + 数字符号页
  AI/AICoordinator.swift       触发源语义 + 流式状态机（SSE / NDJSON / 非流式兜底）
  ClipboardWatcher.swift       changeCount 轮询 + 剪贴板多行拆分
  TextWriter.swift             选区优先写回 + 公共前缀裁剪 + 多次撤销
  UI/UIFactory.swift           统一卡片 / 胶囊按钮 / 标签工具
  UI/ReplyCardView.swift       回复卡（点插入 / 长按菜单 / 左滑换一批）
  UI/PersonaSheetView.swift    对象与人设半屏面板
  Resources/ime_*.bin          构建期生成的词库（随扩展打包）
  Resources/LICENSE-*.txt      数据来源许可（MIT）
tools/build_ime_dict.py        开源词表 → 二进制词库（构建期脚本，不进 App 包）
Shared/                        两端共用
  Models.swift                 AppConfig v3 / ObjectProfile / AnalysisInsight / ReplyResult / TabTask / 模板
  ConfigStore.swift            App Group 配置 + v1/v2→v3 迁移 + 当前对象
  ChatStream.swift             SSE 流式客户端
  NDJSONParser.swift           NDJSON 行缓冲解析 + 结束回落
  PromptBuilder.swift          按 tab 选模板 / 注入人设对象与 NDJSON 输出规则 / 换一批指令
  APIClient.swift              非流式请求（流式不兼容兜底 + 主 App 测试）
  ResponseParser.swift         旧 JSON 数组 / 纯文本解析（NDJSON 解析失败时兜底）
Packaging/entitlements.plist               主 App 的 ldid entitlements（含 App Group）
Packaging/KeyboardExtension.entitlements   键盘扩展的 ldid entitlements（含 App Group）
docs/需求草稿.md                最初的交互草稿（v1 语义，部分已被后续版本取代）
docs/ui-design.html            初版界面设计稿
```

## 词库重建（可选）

原始 txt 不随仓库分发；需要重建时下载开源数据后执行：

```bash
python3 tools/build_ime_dict.py \
  --pinyin  pinyin-data/pinyin.txt \
  --phrase  phrase-pinyin-data/large_pinyin.txt \
  --freq    jieba/dict.txt \
  --out     KeyboardExtension/Resources
```

## 安装与启用

1. 安装 ipa 后打开主 App，按引导填写 Base URL / API Key / 模型名，点「测试」看耗时确认连通。
2. 设置 → 通用 → 键盘 → 键盘 → 添加新键盘 → AI 聊天键盘，并开启「允许完全访问」（AI 功能联网、读剪贴板需要；不开启也能正常打字）。
3. 在微信输入框切到本键盘：直接九宫格 / 26 键打字；复制对方消息后点顶栏「AI」→ 帮我回；输入框草稿 / 选区用「帮我改 / 翻译」；点卡片插入或替换。

## 已知限制

- 自建词库不如系统拼音：没有语言模型长句纠错、没有完整联想 / 云输入；常用词 + 词频 + 用户词频，目标「可用不难用」。
- `documentContextBeforeInput` 在微信里返回长度有限；`selectedText` 也可能为空——选区为空时退回草稿。
- 上下文、结果只在键盘扩展进程内存中，不落盘；切走后不保留历史（收藏 / 最近在 P2）。
- App Group 依赖 TrollStore 下 ldid 写入的 entitlements；若键盘读不到主 App 设置，先看主 App「设置 → 键盘诊断」。
- 流式依赖 OpenAI 兼容端点的 SSE；不支持时自动回退非流式（多等一会儿，但行为与旧版一致）。

## 构建入口

GitHub Actions → **Build Jianpan**（workflow_dispatch），产物 artifact `Jianpan-ipa`（内含 `AIKeyboard.ipa`）。
