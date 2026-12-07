---
name: ios-app-pipeline
description: 把「一个想法」做成可安装 iOS App 的固定流水线——需求梳理、单文件 HTML 交互设计稿、Swift/SwiftUI + XcodeGen 工程、GitHub Actions 无签名构建 ipa、下载校验与交付。当用户说要做 iOS App、要出 ipa、要用 TrollStore/巨魔/自签安装、要「按上次私密相册那套流程再来一个」，或给了 GitHub 仓库并说「你来提交和构建，直到装成功」时使用本技能。
---

# iOS App 交付流水线

四段式：**需求 → 设计稿 → 工程 → CI 出包**。每段都有可验收的实体文件，段末停下来让用户看一眼，确认了再往下走。

默认交付形态：**原生 Swift/SwiftUI、iOS 16+、无签名 ipa（TrollStore 安装）**。用户要求上架或改技术栈时，只换第 4 段的签名方式，前三段不变。

下文用 `$SKILL` 指本技能所在目录，所有脚本都从那里调用：

```bash
SKILL="$HOME/.codebuddy/skills/ios-app-pipeline"   # 按实际安装位置调整
```

## 铁律

1. **决策没锁死不写代码。** 需求阶段产出的是「决策清单」，不是散文。
2. **每段结束必须停下来确认。** 一次只问 3–4 个问题，每题带推荐项；能从默认值推断的直接定下来并标注。
3. **ipa 只能在 macOS runner 上产出。** 本地 Linux 不要折腾签名；仓库是唯一构建通道。
4. **凭据只走「文件 + 环境变量」**：永不写进仓库、永不 echo、永不进命令行参数。
5. **交付前自验**：解包 ipa 查 Info.plist / 架构 / 体积 / SHA256，再给安装步骤。
6. **不可逆操作（删原图、清库、覆盖装）一律二次确认**，且默认不替用户执行。

## 流程总览

| 阶段 | 产出 | 验收方式 | 参考 |
|---|---|---|---|
| 0 需求 | `<App名>-需求说明.md` | 决策清单无「待定」；威胁模型有 ❌ 项 | `references/01-requirements.md` |
| 1 设计稿 | `<App名>-界面设计稿.html` | 双击能点；每屏每按钮都有；无外链 | `references/02-ui-design.md` |
| 2 工程 | Xcode 工程 + Core/UI 分层 | Linux typecheck 通过 | `references/03-project-scaffold.md` |
| 3 CI | 绿色 workflow + ipa artifact | 产物校验通过 | `references/04-ci-ipa.md` |
| 4 交付 | ipa + 安装说明 + SHA256 | 用户装到手机上打开 | `references/05-delivery.md` |

## 阶段 0：需求

先问清楚**只有用户知道的四件事**：给谁用、装在哪（TrollStore / 企业签 / 上架）、最怕丢的是什么、有没有绝对不能做的动作。其余全部由你按默认值补全并标注理由。

从 `assets/requirements-template.md` 复制一份开始填。结构固定：

```
一句话定位 → 决策清单表 → 威胁模型表（✅防住 / ⚠️部分 / ❌防不住）
→ 核心流程（带步骤图）→ 数据模型 → 边界与异常 → 非目标 → 已知局限（用户已接受）
```

**威胁模型必须写出防不住的情况。** 用户信任的是你的诚实，不是你的承诺。

产出后给一句话总结 + 「有哪三条想改？」。不要贴全文。

## 阶段 1：UI 设计稿

单文件 HTML，`file://` 直接打开，离线可用。左侧一台可点的手机，右侧逐屏标注（元素、状态、文案、交互）。

硬性要求：
- 每屏都要有：正常态 / 空态 / 加载 / 错误 / 禁用态（按需）+ 二次确认弹窗
- 图标全部内联 `<symbol>`，**零外链、零 web font**
- 危险操作按钮（删除、清空）视觉上必须比普通按钮弱或明显不同色
- 底部 tab、导航返回、键盘遮挡都要真实呈现，不要只画「理想态」

验收：`python3 "$SKILL/scripts/shoot_ui.py" <html> --out shots/`，逐张看，重点找文字换行、元素重叠、按钮被裁。见 `references/02-ui-design.md`。

## 阶段 2：工程与代码

```bash
# 多 App 仓库（默认推荐）：--dir 指向仓库根，工程生成到 apps/MyApp
python3 "$SKILL/scripts/bootstrap_ios_project.py" \
  --name MyApp --bundle-id com.you.myapp --display-name 我的应用 \
  --dir /workspace/repo --monorepo --min-ios 16.0

# 独立仓库：--dir 就是工程目录
python3 "$SKILL/scripts/bootstrap_ios_project.py" \
  --name MyApp --bundle-id com.you.myapp --display-name 我的应用 \
  --dir /workspace/MyApp --min-ios 16.0
```

生成：`project.yml`（XcodeGen）、`Packaging/entitlements.plist`、`Core/ UI/ App/` 分层骨架、占位 AppIcon；`--monorepo` 时另外写 `apps/MyApp/app.json`、根目录共享 workflow 与该 App 的 9 行入口、根 README 应用表。

- **不提交 `.xcodeproj`**，每次由 `xcodegen generate` 现场生成，避免合并冲突。
- 状态用 `actor`，UI 用 `@MainActor`；`SWIFT_VERSION: 5.0` + `SWIFT_STRICT_CONCURRENCY: minimal`，别在 Swift 6 严格并发上浪费一天。
- 推 CI 前先跑 `bash "$SKILL/scripts/typecheck_core.sh" <源文件...>`，能提前抓掉类型错误（Linux 无 UIKit，只覆盖 Core 层）。缺符号时用 `--shim missing.swift` 补声明。
- 细节与常见编译坑见 `references/03-project-scaffold.md`；做本地加密存储类 App 时另读 `references/06-local-crypto.md`。

## 阶段 3：CI 出 ipa

**一个仓库放多个 App**：`apps/<App>/` 放工程，构建定义只有一份 `_build-ios-app.yml`，每个 App 一个 9 行入口 `build-<App>.yml`。GitHub 只执行仓库根的 workflow，这个结构是唯一可行解，别把 workflow 放进 app 目录。

首次拿到仓库时，**先验证 runner 可用**——历史上 `macos-13`/`macos-14` 会秒取消，`macos-15` 稳定：

```bash
python3 "$SKILL/scripts/push_build.py" --token-file ~/.gh_token --dir /workspace/repo --probe
```

绿了再推正式构建（`--repo` 可省略，从 origin 推断）：

```bash
python3 "$SKILL/scripts/push_build.py" --app MyApp --dir apps/MyApp --token-file ~/.gh_token --wait
```

脚本会：安全推送（token 走 askpass，不落 `.git/config`）→ 没等到自动触发的 run 就手动 dispatch → 轮询本次 commit 的 run → 失败自动拉 `--log-failed` → 成功下载到 `dist/<App>/`。网页上也可以 Actions → `Build MyApp` → Run workflow。

失败对照 `references/04-ci-ipa.md` 的故障表，别盲改。

## 阶段 4：交付

```bash
python3 "$SKILL/scripts/verify_ipa.py" dist/MyApp.ipa --expect-bundle-id com.you.myapp
```

给用户的话必须包含：文件位置、体积、SHA256、**TrollStore 覆盖安装（卸载会连容器一起删）**、以及「这个版本哪些地方没在真机上验证过」。然后 `present_files`。

## 常见坑速查

| 现象 | 原因 | 处理 |
|---|---|---|
| workflow 3 秒 cancelled | runner 镜像不可用 | 换 `macos-15`，先跑探针 |
| `xcodegen: command not found` | 没装 | workflow 里 `brew install xcodegen ldid` |
| 构建成功但装不上 | 缺 entitlements / 架构不对 | `ldid -S` 伪签；`ARCHS=arm64 ONLY_ACTIVE_ARCH=NO` |
| `import CryptoKit` 在 Linux 报错 | 无该模块 | 用 `typecheck_core.sh` 的 stub，不要改业务代码 |
| 设计稿图片全裂 | `src` 少了 `data:image/jpeg;base64,` 前缀 | 统一用注入函数生成，别手拼 |
| 密码框弹「存储密码」 | `textContentType` 默认推断 | 设 `.oneTimeCode` 或 `nil` |
| 升级后数据没了 | 卸载重装 | 文档里写死「覆盖安装」，并提供导出备份 |

## 文件

```
references/01-requirements.md      需求文档模板与提问策略
references/02-ui-design.md         HTML 设计稿规范与验收
references/03-project-scaffold.md  XcodeGen/Info.plist/分层/编译坑
references/04-ci-ipa.md            workflow 解剖与故障排查
references/05-delivery.md          验收与交付话术
references/06-local-crypto.md      本地加密存储的可复用方案（可选）
assets/requirements-template.md    需求文档骨架
assets/ui-design-skeleton.html     设计稿起点（手机+图标+跳转已就绪）
assets/project.yml.tmpl            工程模板
assets/build-ipa.yml.tmpl          CI 模板
assets/entitlements.plist          TrollStore entitlements
assets/CryptoKitStub.swift         Linux 类型检查用的 CryptoKit 桩
assets/gitignore.tmpl
scripts/bootstrap_ios_project.py   生成可编译的工程骨架
scripts/push_build.py              推送 + 等构建 + 下载（含 --probe）
scripts/verify_ipa.py              产物校验
scripts/shoot_ui.py                设计稿截图验收
scripts/typecheck_core.sh          Linux 类型检查
```
