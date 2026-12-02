# GitDesk（Git 控制台）

管 GitHub 账号与仓库的手柄：切号 → 看仓库 → 传/取文件 → 管令牌 → 建仓库。不做 git 客户端。

本人自用，TrollStore 装无签名 ipa，数据全部在本机，只连 `api.github.com` 与 `github.com`。

## 能做什么

| 功能 | 说明 |
|---|---|
| 登录 / 切号 | OAuth Device Flow，浏览器输一次 8 位码；也支持直接粘贴 token |
| 仓库列表 | 搜索、按私有/公开筛选、下拉刷新、离线时给具体错误 |
| 文件树 | 面包屑下钻、最近提交、文件大小 |
| 预览 | 文本（等宽只读）、图片；其他类型直接下载 |
| 上传 | 从「文件」多选，写入当前目录，文件名不变；同名文件先警告再覆盖 |
| 下载 | 100 MB 以内，保存到「文件」 |
| 新建仓库 | 名称实时校验、私有/公开、README 初始化 |
| 令牌 | 列列表、看详情、复制（60 秒后清空剪贴板）、一键吊销 |
| 新建令牌 | 生成**预填好名称/资源所有者/权限/有效期**的 GitHub 页面，你点 Generate 再粘回来 |

## 明确做不到

- **创建 PAT 没有 API**，任何工具都只能半自动。App 会把链接填好，但仓库范围仍需你在网页里点一下。
- 传文件到 `.github/workflows/` 需要 `workflows:write`，否则 403。
- 受保护分支不能直接提交，v1 不做 PR 兜底。
- 单文件上限 100 MB（GitHub API 限制）。
- 不做 git clone/push、PR、Issue、组织管理、仓库删除。

## 结构

```
app.json                     元数据：bundleId / 显示名 / 方案名
project.yml                  XcodeGen 定义，.xcodeproj 不入库
GitDesk/App                  入口、全局状态
GitDesk/Core                 网络、加密存储、模型（不依赖 UIKit）
GitDesk/UI                   一屏一文件
Packaging/entitlements.plist TrollStore 伪签名
docs/ui-design.html          17 屏可点设计稿
```

## 构建

仓库根目录的共享 workflow 负责编译，本 App 的入口在 `.github/workflows/build-GitDesk.yml`。

Actions → **Build GitDesk** → Run workflow。产物 `GitDesk-ipa`。

命令行：

```bash
python3 ~/.codebuddy/skills/ios-app-pipeline/scripts/push_build.py \
  --app GitDesk --token-file ~/.gh_token --wait
```

## 安装

1. ipa 传到手机
2. TrollStore → `+` → 选择 ipa → 安装
3. 首次打开填 OAuth Client ID（OAuth App 需勾选 **Enable Device Flow**）

> **升级必须覆盖安装，不要卸载。** 卸载会连容器一起删，令牌和账号都要重新登录。

## 安全

- 令牌与账号用一个 AES-256-GCM 文件存在 App 沙盒，密钥在钥匙串（`WhenUnlockedThisDeviceOnly`），不进 iCloud 钥匙串、不进备份。
- 沙盒文件拷到电脑，`strings` 搜不到 `ghp_` / `github_pat_`。
- 不设启动锁（本人选择）；切后台会模糊快照，设置里可另开「打开时验证」。
- 复制令牌 60 秒后自动清空剪贴板。
- **清除本机数据不会吊销 GitHub 上的令牌**，要另外去网页删。
