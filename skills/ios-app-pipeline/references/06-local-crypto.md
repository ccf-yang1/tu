# 附录 · 本地加密存储的可复用方案

只在「App 要在本机存敏感文件」时读。若只是普通业务 App，跳过。

## 一、先明确一件事

**加密不解决同步。** 如果原始数据还在系统的云同步目录里（iCloud Drive、照片图库、微信收藏），加密副本再安全也没用。产品流程必须包含「导入 → 加密落盘 → 提示用户清理源」，否则整个 App 是心理安慰。

## 二、密钥层级

```
密码 ──Argon2id(salt, 64MiB, t=3)──┐
                                    ├─ HKDF ─ KEK_password ─┐
图案 ──Argon2id(salt, 96MiB, t=5)──┤                        ├─ AES-GCM 包裹 ─ DEK
        + Keychain(ThisDeviceOnly) ─┘  KEK_pattern ─────────┘
                                                             │
                              fileKey = HKDF(DEK, salt: fileID, info: "app-file-v1")
                                                             │
                                                    每块 AES-256-GCM
```

要点：

- **两个槽包同一个 DEK**。密码槽完全独立（不依赖钥匙串），图案槽与设备绑定。任何一方都能解，永远不会被永久锁死。
- 图案只有约 1600 种合法组合（3×3 四点连线），**必须**混入钥匙串里的随机种子，否则离线爆破几分钟就完。
- 忘记密码 = 数据永久丢失。这一点要在设置密码时用大字讲，不要藏在协议里。

## 三、文件容器格式

自定义头 + 定长块，便于流式处理与完整性校验。

```
偏移  长度  内容
0     4     magic "PVLT"
4     1     version
5     1     flags
6     2     保留
8     16    fileID (UUID)
24    4     chunkSize (默认 1 MiB)
28    4     chunkCount
32    8     plaintextLength
40    ...   密文块（每块 = 12B nonce + ciphertext + 16B tag）
```

每块 AAD 必须包含：`文件头前 40 字节 || 块序号(8B, 大端) || 是否末块(1B)`。

这样三种攻击都会在解密时失败：

| 攻击 | 结果 |
|---|---|
| 删掉最后一块（截断） | 原末块 AAD 标记不匹配 |
| 交换两块顺序 | 块序号不匹配 |
| 把 A 文件的块塞进 B 文件 | 文件头不匹配 |

## 四、落盘

```swift
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
    attributes: [.protectionKey: FileProtectionType.complete.rawValue])
var values = URLResourceValues()
values.isExcludedFromBackup = true
try dir.setResourceValues(values)
```

- `FileProtectionType.complete`：锁屏即不可读（TrollStore 有完整 entitlement 才生效）
- `isExcludedFromBackup = true`：不进 iCloud/Finder 备份
- **不要**把密钥写进 `UserDefaults`；索引（文件名、时间、尺寸）也要整体加密，否则元数据就泄露了

## 五、导出与备份

导出不是「解密后打包」，是**再加密一次**，且用**独立的 salt 和独立密码**：

```
备份文件 = "PVBK" || 版本 || Argon2 参数 || salt || 包裹后的 DEK' || 逐个 .pvlt 原样打包
```

好处：

- 备份密码泄露不影响主库
- 备份文件本身可以放网盘（它已经是密文）
- 跨设备恢复时，主库密码不需要告诉任何人

## 六、桌面端自救工具

App 里加一个导出，再配一个 Python 解密脚本（`tools/vault_tool.py`），价值极高：

- 手机丢了/App 装不回来时，数据还能救
- **它是加密实现的独立验证**：Python 能解开 Swift 写的文件，说明格式与参数没错

参数必须与 App 完全一致：Argon2 版本 `ARGON2_VERSION_13`、type `Argon2id`、salt 长度 16、输出 32 字节、HKDF-SHA256、`info` 字符串逐字节一致。

用 `argon2-cffi` + `cryptography` 实现，跑一遍三文件多块的往返测试，并做一次**篡改检测**（改一个字节必须报错）。

## 七、常见的伪安全

| 做法 | 为什么不够 |
|---|---|
| 只用 `FileProtectionType.complete` | 设备解锁状态下等于明文，且备份可能带走 |
| 密码直接 SHA256 当密钥 | 无盐、无迭代，GPU 秒破 |
| 全库一个固定 nonce | GCM 重用 nonce 直接泄露明文异或 |
| 加密了文件但文件名是明文 | 元数据泄露（数量、时间、尺寸） |
| 把密码存 Keychain 换 Face ID | 越狱环境下 Keychain 可读；且用户以为「有密码」 |
| 自研加密算法 | 不要 |

## 八、性能锚点

- Argon2id 64 MiB / t=3：A 系列芯片约 0.35–0.6s，用于每次解锁可接受；超过 1s 用户会觉得卡
- AES-GCM 1 MiB 分块：iPhone 上约 300–600 MB/s，导入 100 张照片在数秒内
- 缩略图必须预生成并同样加密，否则列表滚动时要反复解密原图
