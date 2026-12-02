# PrivateVault（私密相册）

一个**只把照片存在本机、逐张加密**的 iOS App。用来防的不是"别人翻你手机"，而是"云服务被攻破后相册整包泄漏"。

- 原生 Swift / SwiftUI，iOS 16+
- 不联网、不申请相册权限、不进 iCloud 备份
- 密码 + 图案双解锁，图案绑定本机钥匙串
- 导出的是加密 `.vault` 包，导出密码与库密码分离
- 为 TrollStore（巨魔）自用构建，输出未签名 `.ipa`

## 它解决什么问题

iCloud 照片是**同步**，不是只做备份。只要原图还在系统相册、iCloud 照片还开着，这些照片早就已经上传了。

所以真正的安全流程是：

```
选图导入 → 加密写入本地 → 校验 → 到系统相册删除原图
```

App 只负责前半段并持续提醒后半段。**原图不删，加密收益接近零** —— 这一点在 App 里会被反复提示，而不是藏在小字里。

## 目录结构

```
project.yml                 XcodeGen 工程定义（不提交 .xcodeproj）
Vendor/argon2/              Argon2id 官方参考实现（C，已验证与 Python 输出一致）
PrivateVault/
  App/                      入口、状态机
  Core/                     加密、容器格式、索引、导入导出
  UI/                       全部界面
Packaging/entitlements.plist TrollStore 伪签名用
../../.github/workflows/   共享构建（根目录，手动触发）
tools/vault_tool.py         电脑端紧急解密工具（Python）
```

## 本地构建

```bash
brew install xcodegen
xcodegen generate
open PrivateVault.xcodeproj
```

真机运行需要你自己的签名；只想出 ipa 的话直接看下面的 CI。

## 自动构建 ipa

本 App 在 monorepo 的 `apps/PrivateVault/` 下，构建定义在仓库根：

- `.github/workflows/_build-ios-app.yml` 公共构建流程
- `.github/workflows/build-PrivateVault.yml` 本 App 入口

触发方式：Actions → **Build PrivateVault** → Run workflow。
产物在该次 run 的 Artifacts 里（`PrivateVault-ipa`）。

命令行：

```bash
python3 ~/.codebuddy/skills/ios-app-pipeline/scripts/push_build.py \
  --app PrivateVault --token-file ~/.gh_token --wait
```

本地手动构建：

```bash
xcodebuild -project PrivateVault.xcodeproj -scheme PrivateVault \
  -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" ARCHS=arm64 build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/PrivateVault.app Payload/
zip -qry PrivateVault.ipa Payload
```

## 安装（TrollStore）

1. 把 `PrivateVault.ipa` 传到手机（AirDrop / 文件 App 均可）
2. TrollStore → 右上角 `+` → Install IPA File → 选中它
3. 首次打开设置主密码

> **升级时务必覆盖安装，不要卸载。** TrollStore 卸载会连同容器一起删除，照片和密钥都会没。唯一保险是定期导出 `.vault` 备份。

## 安全设计

| 层 | 做法 |
|---|---|
| 系统 | 目录标记 `isExcludedFromBackup`，文件 `completeFileProtection`（锁屏即加密） |
| 文件 | 每张图 AES-256-GCM 分块加密，逐文件独立子密钥 `HKDF(DEK, fileID)` |
| 完整性 | 每块 AAD 绑定「文件头 + 块序号 + 是否末块」，重排/截断/拼接都会校验失败 |
| 密钥 | 密码 → Argon2id(64MiB, t=3) → HKDF → KEK，KEK 用 AES-GCM 包裹 DEK |
| 图案 | 图案 → Argon2id(96MiB, t=5) → 与 Keychain `ThisDeviceOnly` 随机密钥合并 HKDF → KEK |
| 元数据 | 索引整体加密（文件名、时间、尺寸都在里面），缩略图同样加密 |
| 导出 | 独立 salt + 独立 Argon2 参数，导出密码只保护那一个备份文件 |

**为什么图案要绑 Keychain**：3×3 图案 4 点的有效组合只有约 1624 种，光靠 Argon2 是挡不住离线枚举的。混入一枚只存在于本机钥匙串的随机密钥后，攻击者拿到整个保险库文件也无法重建图案槽。代价是换机/重装后图案失效，用密码即可恢复。

**密码框为什么设成 `oneTimeCode`**：防止 iOS 弹出"存储到 iCloud 钥匙串"。库密码被同步上云，和整个产品目的正好相反。

## 电脑端紧急解密

见 `tools/vault_tool.py`。当你打不开 App、但还留着备份或整机文件时，可以用它在电脑上把照片解出来：

```bash
pip3 install argon2-cffi cryptography
python3 tools/vault_tool.py info    /path/to/Vault
python3 tools/vault_tool.py decrypt /path/to/Vault --password '你的密码' --out ./photos
```

它读的是同一套格式，因此**格式一旦改动，两边必须同步**。

## 已知限制

- 密码或图案全丢 = 数据永久丢失，没有找回通道
- 图案锁不跨设备，换机后只能用密码
- 回收站 7 天后自动清除，不可恢复
- 只支持图片，不做视频与 Live Photo
