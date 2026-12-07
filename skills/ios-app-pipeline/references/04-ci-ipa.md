# 阶段 3 · GitHub Actions 出无签名 ipa

## 一、第一件事：探针

新仓库（或换了账号）第一次构建前，先花 40 秒确认 runner 活着。历史上 `macos-13` / `macos-14` 在没有对应镜像配额时**几秒内直接 cancelled**，日志是空的，看起来像 workflow 写错了，其实什么都没跑。

```yaml
# .github/workflows/probe.yml
name: Probe
on: workflow_dispatch
jobs:
  probe:
    runs-on: macos-15
    steps:
      - run: xcodebuild -version
```

手动触发，绿了再写正式 workflow。同一账号下 `macos-15` 目前最稳（Xcode 16.x）。

## 二、workflow 解剖

完整模板：`assets/build-ipa.yml.tmpl`。六个动作，缺一不可：

```yaml
on:
  push: { branches: [main] }
  workflow_dispatch:
concurrency:                       # 连推两次不要叠着跑
  group: build-${{ github.ref }}
  cancel-in-progress: true

jobs:
  build:
    runs-on: macos-15
    timeout-minutes: 40            # 卡住时不要烧 6 小时

    steps:
      - uses: actions/checkout@v4
      - run: brew install xcodegen ldid
      - run: xcodegen generate
      - run: |
          xcodebuild -project MyApp.xcodeproj -scheme MyApp \
            -configuration Release -sdk iphoneos -derivedDataPath build \
            CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
            CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
            ARCHS=arm64 ONLY_ACTIVE_ARCH=NO build
      - run: |
          APP="build/Build/Products/Release-iphoneos/MyApp.app"
          test -d "$APP"
          mkdir -p Payload && cp -R "$APP" Payload/
          ldid -SPackaging/entitlements.plist "Payload/MyApp.app/MyApp" || true
          zip -qry MyApp.ipa Payload
          shasum -a 256 MyApp.ipa | tee -a "$GITHUB_STEP_SUMMARY"
      - uses: actions/upload-artifact@v4
        with: { name: MyApp-ipa, path: MyApp.ipa, retention-days: 30 }
```

关键点：

- `set -o pipefail` + `tee build.log | tail -n 120`：日志太长会截断，只留尾部定位错误；失败时把 `build.log` 也传上去
- `test -d "$APP"`：产物路径写错时立刻失败，不要静默打出一个空 ipa
- `ldid ... || true`：伪签名失败不该阻断出包（未签名 ipa TrollStore 也能装）
- `-derivedDataPath build`：让产物路径可预测

## 三、推送与等待

不要手写一堆 `git`/`curl`。用脚本：

```bash
python3 scripts/push_build.py \
  --repo owner/name \
  --token-file ~/.gh_token \
  --dir /workspace/MyApp \
  --wait --out dist/
```

它做的事：

1. 校验 token（`GET /user`），确认权限
2. 用 `GIT_ASKPASS` 临时脚本推送，**token 不写进 `.git/config`、不出现在命令行**
3. 记录 `git rev-parse HEAD`，轮询 `gh run list` 找**这个 sha** 的 run（不要拿「最新一个」，并发时会拿错）
4. 失败 → `gh run view <id> --log-failed` 直接打印关键行
5. 成功 → `gh run download` 到 `dist/`，调用 `verify_ipa.py`

token 存法：

```bash
umask 077; printf '%s' "ghp_xxx" > ~/.gh_token    # 600
```

`.gitignore` 里加 `.gh_token`、`*.p12`、`*.mobileprovision`。**任何时候不要 `echo $TOKEN`**。

## 四、故障表

| 现象 | 判断依据 | 处理 |
|---|---|---|
| 3 秒 cancelled，无日志 | run 状态 cancelled 且 steps 为空 | runner 镜像不可用，换 `macos-15` |
| `xcodegen: command not found` | 日志首行 | `brew install xcodegen ldid`（`brew` 偶发超时，重试一次） |
| `error: Signing for "X" requires a development team` | 编译阶段 | 确认 `CODE_SIGNING_ALLOWED=NO` 传到了 xcodebuild |
| `No such module 'CryptoKit'` | 本地 Linux 才出现 | 不是 CI 问题；本地用 stub 做 typecheck |
| `building for iOS, but linking in object file built for macOS` | 混入宿主库 | Vendor 里不要放预编译 `.a`，用源码 |
| `Command PhaseScriptExecution failed` | 脚本阶段 | 设 `ENABLE_USER_SCRIPT_SANDBOXING: NO` |
| ipa 只有几 KB | zip 前 `Payload` 为空 | 检查 `test -d`、scheme 名、configuration |
| 装到手机闪退 | 缺 entitlement / 架构错 | `ldid -S`；`unzip -l` 看是否有 arm64 |
| 上传 artifact 403 | 配额 | `retention-days: 7`，或改用 Release 附件 |

排查顺序永远是：**看 run 的 conclusion → 看失败那一步的原始日志 → 再看代码**。不要凭症状改代码。

## 五、用 curl 也行（没装 gh 时）

```bash
# 触发
curl -sS -X POST -H "Authorization: Bearer $TOKEN" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/repos/$REPO/actions/workflows/build-ipa.yml/dispatches \
  -d '{"ref":"main"}'

# 查状态
curl -sS -H "Authorization: Bearer $TOKEN" \
  "https://api.github.com/repos/$REPO/actions/runs?head_sha=$SHA" \
  | jq -r '.workflow_runs[0] | "\(.id) \(.status) \(.conclusion)"'
```

下载 artifact 需要先拿 `archive_download_url`，响应是 zip 包（`-L` 跟随重定向）。

## 六、构建成功的判据

不是「workflow 绿了」，而是这三条同时成立：

1. `conclusion == success`
2. artifact 里确实有 `.ipa`，且 > 500 KB
3. `verify_ipa.py` 通过：bundle id 对、`MinimumOSVersion` 对、可执行文件是 arm64、有 `Payload/` 结构

## 七、一个仓库放多个 App（monorepo）

### 硬约束

GitHub 只认 **仓库根目录** 的 `.github/workflows/*.yml`，放在 `apps/xxx/.github/` 里不会被执行。所以「workflow 放在 app 目录下」只能改成：**定义共享、入口按 App 各一个**。

```
.github/workflows/
  _build-ios-app.yml     公共构建（workflow_call，不在左侧列表里手动跑）
  build-PrivateVault.yml 9 行，只声明 app: PrivateVault
  build-Ledger.yml       9 行，只声明 app: Ledger
apps/
  PrivateVault/  app.json  project.yml  PrivateVault/  Packaging/
  Ledger/        ...
```

新增一个 App = 加一个目录 + 复制一份 9 行的入口文件。公共构建一行都不用改。

### 共享 workflow 要点

```yaml
on:
  workflow_call:
    inputs:
      app: { required: true, type: string }

jobs:
  build:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v4
      - name: Read app metadata
        working-directory: apps/${{ inputs.app }}
        run: python3 -c 'import json;...' >> "$GITHUB_OUTPUT"
      - name: Generate
        working-directory: apps/${{ inputs.app }}
        run: xcodegen generate
      ...
      - uses: actions/upload-artifact@v4
        with:
          name: ${{ inputs.app }}-ipa
          path: apps/${{ inputs.app }}/${{ steps.meta.outputs.product }}.ipa
```

三个坑：

1. **不要用 job 级 `defaults.run.working-directory` 配表达式**，容易踩到作用域问题；每个 `run` 步骤单独写 `working-directory` 最稳。
2. **`uses:` 步骤的 path 相对仓库根**，不是 working-directory。上传 artifact 要写全路径。
3. **shell 变量不跨步骤**：`SIZE`/`SHA` 在打包步骤算完，到下一步就没了；要么写 `$GITHUB_OUTPUT`，要么在使用它的步骤里重算。

### 手动触发与取包

Actions 左侧会按 `name:` 列出每一个 App（`Build PrivateVault`、`Build Ledger`），点进去 `Run workflow` 即可，互不影响。

命令行：

```bash
python3 "$SKILL/scripts/push_build.py" --app PrivateVault --dir apps/PrivateVault --wait
```

- `--app` 自动对应 `build-<App>.yml`，产物落到 `dist/<App>/`
- `--repo` 可省略，脚本从 `origin` 推断
- 如果 workflow 只监听 `workflow_dispatch`（monorepo 的默认做法），推完不会自动跑，脚本会自动 dispatch 一次再等

### 路径与并发

- 入口文件加 `concurrency: {group: build-<App>, cancel-in-progress: true}`，避免连点两次叠着跑
- 只在手动触发，所以不需要 `paths:` 过滤；如果改成 push 触发，务必加 `paths: ["apps/<App>/**", ".github/workflows/**"]`
- 每个 App 的 `app.json` 是唯一元数据来源（scheme、bundle id、最低系统），CI 与本地脚本都读它，避免两处写死对不上

### 迁移已有单 App 仓库

```bash
mkdir -p apps/AppName
git mv AppName-src project.yml Packaging Vendor tools README.md apps/AppName/
git rm .github/workflows/build-ipa.yml
# 新建 _build-ios-app.yml 与 build-AppName.yml，推送后手动触发一次验证
```

`project.yml` 里的路径都是相对它自己所在目录的，整体平移后 `xcodegen generate` 在 `apps/AppName` 下执行即可，不需要改内容。
