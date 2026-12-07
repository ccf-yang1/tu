#!/usr/bin/env python3
"""从模板生成一个可构建的 iOS 工程骨架（XcodeGen + SwiftUI + TrollStore ipa 流水线）。

用法：
    python3 bootstrap_ios_project.py \
        --name MyApp --bundle-id com.you.myapp --display-name 我的应用 \
        --dir /workspace/MyApp

生成的目录：
    project.yml                    XcodeGen 工程定义（.xcodeproj 不入库）
    Packaging/entitlements.plist   TrollStore 伪签名用
    .github/workflows/build-ipa.yml
    .gitignore / README.md
    MyApp/App|Core|UI|Resources    分层骨架（可直接编译）
    docs/ui-design.html            设计稿起点
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

SKILL_DIR = Path(__file__).resolve().parent.parent
ASSETS = SKILL_DIR / "assets"

APP_SWIFT = """import SwiftUI

@main
struct {name}App: App {{
    @StateObject private var model = AppModel()

    var body: some Scene {{
        WindowGroup {{
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }}
    }}
}}
"""

MODEL_SWIFT = """import Foundation
import SwiftUI

/// 全局状态。UI 层只读这里，所有磁盘操作交给 Core 里的 actor。
@MainActor
final class AppModel: ObservableObject {{
    enum Phase {{
        case launching
        case ready
    }}

    @Published private(set) var phase: Phase = .launching
    @Published var toast: String?

    func bootstrap() async {{
        // TODO: 在这里做启动检查（迁移、恢复上次状态、预热缓存）
        phase = .ready
    }}

    func show(_ message: String) {{
        toast = message
    }}
}}
"""

ROOT_SWIFT = """import SwiftUI

struct RootView: View {{
    @EnvironmentObject private var model: AppModel

    var body: some View {{
        ZStack {{
            DS.background.ignoresSafeArea()
            switch model.phase {{
            case .launching:
                ProgressView().tint(DS.accent)
            case .ready:
                PlaceholderHome()
            }}
        }}
        .task {{ await model.bootstrap() }}
    }}
}}

private struct PlaceholderHome: View {{
    var body: some View {{
        VStack(spacing: 14) {{
            Image(systemName: "shippingbox")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(DS.accent)
            Text("工程已就绪")
                .font(.title3.weight(.semibold))
            Text("把这里替换成第一个真实页面")
                .font(.footnote)
                .foregroundStyle(DS.textSecondary)
        }}
    }}
}}
"""

DS_SWIFT = """import SwiftUI

/// 设计令牌集中在这里，颜色/圆角/间距只从这里取。
enum DS {{
    static let background = Color(red: 0.043, green: 0.047, blue: 0.059)
    static let panel = Color(red: 0.078, green: 0.086, blue: 0.106)
    static let line = Color.white.opacity(0.08)
    static let text = Color(red: 0.949, green: 0.957, blue: 0.973)
    static let textSecondary = Color(red: 0.659, green: 0.690, blue: 0.749)
    static let accent = Color(red: 0.357, green: 0.549, blue: 1.0)

    static let radiusM: CGFloat = 14
    static let radiusL: CGFloat = 22
    static let gap: CGFloat = 16
}}
"""

STORAGE_SWIFT = """import Foundation

/// 所有磁盘读写都在这个 actor 里串行执行，UI 只 await 结果。
actor Storage {{
    static let shared = Storage()

    private let root: URL

    init() {{
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("Data", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableRoot = root
        try? mutableRoot.setResourceValues(values)
    }}

    func url(for name: String) -> URL {{
        root.appendingPathComponent(name)
    }}

    func write(_ data: Data, to name: String) throws {{
        try data.write(to: url(for: name), options: [.atomic, .completeFileProtection])
    }}

    func read(_ name: String) throws -> Data {{
        try Data(contentsOf: url(for: name))
    }}
}}
"""

BRIDGING = """//
//  {name}-Bridging-Header.h
//  Swift 与 C 源码之间的桥接。没有 C 依赖时可以删掉本文件与 project.yml 里对应的两行。
//

#ifndef {upper}_BRIDGING_HEADER_H
#define {upper}_BRIDGING_HEADER_H

// #include <mylib.h>

#endif
"""

README = """# {display}

{display} —— 用 XcodeGen 描述工程，GitHub Actions 产出无签名 ipa（TrollStore 安装）。

## 结构

```
project.yml                 工程定义，.xcodeproj 不入库
{name}/App                  入口与全局状态
{name}/Core                 磁盘、加密、业务逻辑（尽量不依赖 UIKit）
{name}/UI                   一屏一文件
Packaging/entitlements.plist TrollStore 伪签名
docs/ui-design.html         界面设计稿
```

## 本地构建

```bash
brew install xcodegen
xcodegen generate
open {name}.xcodeproj
```

## 自动出包

推送到 `main` 触发 `.github/workflows/build-ipa.yml`，产物在 Actions 的 Artifacts 里。

手动构建：

```bash
xcodebuild -project {name}.xcodeproj -scheme {name} \\
  -configuration Release -sdk iphoneos -derivedDataPath build \\
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" ARCHS=arm64 build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/{name}.app Payload/
ldid -SPackaging/entitlements.plist "Payload/{name}.app/{name}" || true
zip -qry {name}.ipa Payload
```

## 安装

1. ipa 传到手机
2. TrollStore → `+` → 选择 ipa → 安装
3. 首次打开按引导初始化

> **升级必须覆盖安装，不要卸载。** 卸载会连容器一起删，数据不可恢复。
"""


def die(msg: str) -> None:
    print(f"错误：{msg}", file=sys.stderr)
    sys.exit(1)


def unbrace(text: str) -> str:
    """把模板里为 str.format 转义的双大括号还原成单个。"""
    return text.replace("{{", "{").replace("}}", "}")


def render(template: str, mapping: dict[str, str]) -> str:
    out = template
    for key, value in mapping.items():
        out = out.replace("{{" + key + "}}", value)
    # Swift 源码里的大括号为了兼容 str.format 写成了双份，这里还原
    return out.replace("{{", "{").replace("}}", "}")


def write(path: Path, content: str, mode: int | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    if mode:
        os.chmod(path, mode)


def register_app(root: Path, name: str, display: str, bundle_id: str, min_ios: str) -> None:
    """在根 README 的应用表里补一行（依赖 <!-- apps:table --> 标记）。"""
    readme = root / "README.md"
    row = f"| [{name}](apps/{name}/README.md) | {display} | `{bundle_id}` | iOS {min_ios} | Actions → **Build {name}** |"
    if not readme.exists():
        readme.write_text(
            "# 自用 iOS App 仓库\n\n每个 App 一个目录，手动触发构建。\n\n"
            "## 应用\n\n<!-- apps:table -->\n| App | 说明 | Bundle ID | 最低系统 | 构建入口 |\n"
            "|---|---|---|---|---|\n" + row + "\n", encoding="utf-8")
        print("已创建根 README（应用表已加入）")
        return
    text = readme.read_text(encoding="utf-8")
    if row in text:
        return
    marker = "<!-- apps:table -->"
    if marker in text:
        idx = text.index(marker) + len(marker)
        head, tail = text[:idx], text[idx:]
        lines = tail.splitlines(keepends=True)
        insert_at = 0
        for i, line in enumerate(lines):
            if line.lstrip().startswith("|"):
                insert_at = i + 1
            elif insert_at:
                break
        lines.insert(insert_at, row + "\n")
        readme.write_text(head + "".join(lines), encoding="utf-8")
        print("根 README 应用表已更新")
    else:
        print(f"提示：在根 README 的应用表里手动加一行：\n  {row}")


def make_icon(path: Path, accent: tuple[int, int, int] = (91, 140, 255)) -> bool:
    try:
        from PIL import Image, ImageDraw, ImageFilter
    except ImportError:
        print("提示：未安装 Pillow，跳过占位图标生成（xcodegen 需要 AppIcon，请自行放一张 1024x1024）")
        return False

    size = 1024
    img = Image.new("RGB", (size, size))
    draw = ImageDraw.Draw(img)

    # 垂直渐变
    top = (18, 22, 34)
    bottom = (8, 9, 12)
    for y in range(size):
        t = y / (size - 1)
        draw.line(
            [(0, y), (size, y)],
            fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)),
        )

    # 柔和光斑
    glow = Image.new("L", (size, size), 0)
    gd = ImageDraw.Draw(glow)
    gd.ellipse([-size * 0.15, -size * 0.35, size * 0.75, size * 0.45], fill=70)
    glow = glow.filter(ImageFilter.GaussianBlur(180))
    img = Image.composite(Image.new("RGB", (size, size), accent), img, glow)

    draw = ImageDraw.Draw(img)
    # 圆环 + 中心点
    cx = cy = size // 2
    r = int(size * 0.24)
    width = int(size * 0.035)
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(255, 255, 255, 235), width=width)
    dot = int(size * 0.055)
    draw.ellipse([cx - dot, cy - dot, cx + dot, cy + dot], fill=(255, 255, 255, 240))

    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    return True


def main() -> None:
    ap = argparse.ArgumentParser(description="生成 iOS 工程骨架")
    ap.add_argument("--name", required=True, help="工程/Target 名，英文驼峰，如 MyApp")
    ap.add_argument("--bundle-id", required=True, help="如 com.you.myapp")
    ap.add_argument("--display-name", required=True, help="桌面显示名，可中文")
    ap.add_argument("--dir", required=True, help="工程目录")
    ap.add_argument("--min-ios", default="16.0")
    ap.add_argument("--device-family", default="1", help="1=iPhone, 2=iPad, 1,2=两者")
    ap.add_argument("--force", action="store_true", help="目录非空时仍然写入（覆盖同名文件）")
    ap.add_argument("--monorepo", action="store_true",
                    help="多 App 仓库模式：--dir 视为仓库根，工程生成到 <根>/apps/<Name>，并写入共享 workflow")
    args = ap.parse_args()

    name = args.name.strip()
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", name):
        die("--name 必须是英文开头、只含字母数字下划线的标识符（会用作 Target 与文件名）")
    if not re.fullmatch(r"[A-Za-z0-9.\-]+", args.bundle_id):
        die("--bundle-id 只能包含字母数字点与连字符")

    root = Path(args.dir).expanduser().resolve()
    dest = root / "apps" / name if args.monorepo else root
    if dest.exists() and any(dest.iterdir()) and not args.force:
        die(f"{dest} 不是空目录；确认要覆盖请加 --force")
    if args.monorepo and not dest.is_relative_to(root):
        die("内部错误：monorepo 目录计算异常")

    mapping = {
        "NAME": name,
        "BUNDLE_ID": args.bundle_id,
        "BUNDLE_PREFIX": ".".join(args.bundle_id.split(".")[:2]) or "com.example",
        "DISPLAY_NAME": args.display_name,
        "MIN_IOS": args.min_ios,
        "DEVICE_FAMILY": args.device_family,
        "upper": name.upper(),
    }

    # ---- 模板文件 ----
    templates = [
        ("project.yml.tmpl", "project.yml"),
        ("entitlements.plist", "Packaging/entitlements.plist"),
    ]
    if not args.monorepo:
        templates += [
            ("build-ipa.yml.tmpl", ".github/workflows/build-ipa.yml"),
            ("gitignore.tmpl", ".gitignore"),
        ]
    for src_name, dst_name in templates:
        src = ASSETS / src_name
        if not src.exists():
            die(f"模板缺失：{src}")
        write(dest / dst_name, render(src.read_text(encoding="utf-8"), mapping))

    # ---- Swift 骨架 ----
    app_dir = dest / name
    write(app_dir / "App" / f"{name}App.swift", APP_SWIFT.format(name=name))
    write(app_dir / "App" / "AppModel.swift", unbrace(MODEL_SWIFT))
    write(app_dir / "Core" / "Storage.swift", unbrace(STORAGE_SWIFT))
    write(app_dir / "UI" / "DesignSystem.swift", unbrace(DS_SWIFT))
    write(app_dir / "UI" / "RootView.swift", unbrace(ROOT_SWIFT))
    write(app_dir / f"{name}-Bridging-Header.h", BRIDGING.format(name=name, upper=mapping["upper"]))

    # ---- 资源 ----
    assets = app_dir / "Resources" / "Assets.xcassets"
    write(
        assets / "Contents.json",
        '{\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n',
    )
    write(
        assets / "AccentColor.colorset" / "Contents.json",
        """{
  "colors" : [
    {
      "color" : {
        "color-space" : "srgb",
        "components" : { "alpha" : "1.000", "blue" : "1.000", "green" : "0.549", "red" : "0.357" }
      },
      "idiom" : "universal"
    }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
""",
    )
    write(
        assets / "AppIcon.appiconset" / "Contents.json",
        """{
  "images" : [
    {
      "filename" : "icon-1024.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
""",
    )
    made = make_icon(assets / "AppIcon.appiconset" / "icon-1024.png")
    if not made:
        print("⚠️  需要手动放置 icon-1024.png，否则 xcodegen 构建会失败")

    # ---- monorepo 的根级文件 ----
    if args.monorepo:
        workflows = root / ".github" / "workflows"
        shared = workflows / "_build-ios-app.yml"
        if not shared.exists():
            write(shared, (ASSETS / "_build-ios-app.yml.tmpl").read_text(encoding="utf-8"))
        write(workflows / f"build-{name}.yml",
              render((ASSETS / "build-app.yml.tmpl").read_text(encoding="utf-8"), mapping))
        if not (root / ".gitignore").exists():
            write(root / ".gitignore", (ASSETS / "gitignore.tmpl").read_text(encoding="utf-8"))
        write(dest / "app.json", json.dumps({
            "name": name,
            "displayName": args.display_name,
            "bundleId": args.bundle_id,
            "minIOS": args.min_ios,
            "scheme": name,
            "summary": "",
        }, ensure_ascii=False, indent=2) + "\n")
        register_app(root, name, args.display_name, args.bundle_id, args.min_ios)

    # ---- 文档 ----
    write(dest / "README.md", README.format(name=name, display=args.display_name))
    design = ASSETS / "ui-design-skeleton.html"
    if design.exists():
        write(dest / "docs" / "ui-design.html", design.read_text(encoding="utf-8").replace("{{APP}}", args.display_name))

    # ---- git ----
    git_root = root if args.monorepo else dest
    if not (git_root / ".git").exists():
        try:
            subprocess.run(["git", "init", "-q", "-b", "main"], cwd=git_root, check=True)
            print("已初始化 git 仓库（未提交）")
        except Exception as exc:  # noqa: BLE001
            print(f"提示：git init 跳过（{exc}）")

    print(f"\n✅ 工程骨架已生成：{dest}")
    print(f"   bundle id : {args.bundle_id}")
    print(f"   部署版本  : iOS {args.min_ios}")
    print("\n下一步：")
    print("   1. 写真实页面，替换 UI/RootView.swift 里的占位")
    if args.monorepo:
        print(f"   2. cd {root} && git add -A && git commit -m 'feat({name}): init'")
        print(f"   3. python3 {SKILL_DIR}/scripts/push_build.py --app {name} --dir apps/{name} --token-file ~/.gh_token --wait")
        print("   4. 或在网页 Actions → Build " + name + " → Run workflow")
    else:
        print(f"   2. cd {dest} && git add -A && git commit -m 'init'")
        print(f"   3. python3 {SKILL_DIR}/scripts/push_build.py --token-file ~/.gh_token --dir {dest} --wait")


if __name__ == "__main__":
    main()
