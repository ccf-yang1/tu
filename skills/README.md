# 技能（Skills）

放在这里的技能都能直接装进 WorkBuddy / CodeBuddy 使用，也是本仓库各 App 的实际生产工具。

| 技能 | 用途 | 入口 |
|---|---|---|
| [ios-app-pipeline](ios-app-pipeline/SKILL.md) | 从一个想法到可安装 ipa：需求梳理 → HTML 设计稿 → SwiftUI 工程 → GitHub Actions 无签名出包 | `SKILL.md` |

## 安装

技能目录名必须与 `SKILL.md` 里的 `name` 一致。

```bash
git clone https://github.com/ccf-yang1/tu.git
cp -R tu/skills/ios-app-pipeline ~/.codebuddy/skills/
```

已经有旧版时用 `cp -R` 覆盖前先删掉旧目录，避免残留文件：

```bash
rm -rf ~/.codebuddy/skills/ios-app-pipeline
cp -R tu/skills/ios-app-pipeline ~/.codebuddy/skills/
```

也可以只取打包好的 `.skill` 文件（zip），解压到 `~/.codebuddy/skills/`。

## 打包成 .skill

```bash
./skills/package.sh ios-app-pipeline
# → dist/ios-app-pipeline.skill
```

`.skill` 就是一个 zip，根目录是 `<技能名>/`。产物不进仓库（`dist/` 已忽略），需要时现场打。

## 更新约定

1. 直接改这里的源码，**不要**只改 `~/.codebuddy/skills/` 里的副本。
2. 改完在本地装一次，跑一遍真实任务验证。
3. 提交时在 commit message 里写清改的是哪一段（需求 / 设计稿 / 工程 / CI）。
4. `SKILL.md` 顶部的 `description` 决定技能何时被触发，改它要谨慎——它是路由器，不是简介。
