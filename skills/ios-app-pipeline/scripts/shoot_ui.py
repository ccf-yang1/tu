#!/usr/bin/env python3
"""给单文件 HTML 设计稿拍验收截图，并打印渲染问题（console 报错、资源缺失、横向溢出）。

    python3 shoot_ui.py 设计稿.html --out shots/
    python3 shoot_ui.py 设计稿.html --out shots/ --all-screens   # 逐屏截手机区域

输出：
    shots/full-1440.png        整页
    shots/phone-<id>.png       手机区域（每个屏一张）
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("html")
    ap.add_argument("--out", default="shots")
    ap.add_argument("--width", type=int, default=1440)
    ap.add_argument("--selector", default="#live", help="手机/画布容器选择器")
    ap.add_argument("--all-screens", action="store_true", help="逐屏截图")
    ap.add_argument("--scale", type=float, default=2.0)
    args = ap.parse_args()

    src = Path(args.html).expanduser().resolve()
    if not src.is_file():
        sys.exit(f"文件不存在：{src}")
    out = Path(args.out).expanduser().resolve()
    out.mkdir(parents=True, exist_ok=True)

    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        sys.exit("未安装 playwright：sudo pip3 install playwright && python3 -m playwright install chromium")

    issues: list[str] = []

    with sync_playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_page(viewport={"width": args.width, "height": 1000},
                                device_scale_factor=args.scale)
        page.on("console", lambda m: issues.append(f"console.{m.type}: {m.text[:200]}")
                if m.type in ("error", "warning") else None)
        page.on("pageerror", lambda e: issues.append(f"pageerror: {str(e)[:200]}"))
        page.on("requestfailed", lambda r: issues.append(f"资源加载失败: {r.url[:120]} "
                                                       f"({r.failure or 'unknown'})"))

        page.goto(src.as_uri(), wait_until="networkidle")
        page.wait_for_timeout(600)

        full = out / f"full-{args.width}.png"
        page.screenshot(path=str(full), full_page=True)
        print(f"整页 → {full}")

        overflow = page.evaluate("() => document.documentElement.scrollWidth - window.innerWidth")
        if overflow > 2:
            issues.append(f"页面横向溢出 {overflow}px（内容被裁）")

        # 手机区域
        el = page.query_selector(args.selector)
        if el:
            phone = out / "phone-current.png"
            el.screenshot(path=str(phone))
            print(f"手机 → {phone}")

            if args.all_screens:
                ids = page.evaluate(
                    "() => [...document.querySelectorAll('.screen')].map(s => s.id)"
                ) or []
                for i, sid in enumerate(ids, 1):
                    ok = page.evaluate(
                        "id => { if (typeof show !== 'function') return false; show(id); return true; }", sid
                    )
                    if not ok:
                        break
                    page.wait_for_timeout(250)
                    shot = out / f"phone-{i:02d}-{sid}.png"
                    el.screenshot(path=str(shot))
                if ids:
                    print(f"逐屏 → {len(ids)} 张")

                    # 单屏内容是否溢出手机高度
                    for sid in ids:
                        page.evaluate("id => typeof show === 'function' && show(id)", sid)
                        page.wait_for_timeout(120)
                        bad = page.evaluate(
                            """() => [...document.querySelectorAll('.screen.active .body')]
                                 .filter(b => b.scrollHeight - b.clientHeight > 4 && b.clientHeight > 0).length"""
                        )
                        if bad:
                            issues.append(f"{sid} 内容区需要滚动（确认这是预期的，不是被挤爆）")
        else:
            issues.append(f"找不到选择器 {args.selector}，跳过手机截图")

        browser.close()

    print("\n── 检查结果 ──")
    if issues:
        for item in issues:
            print("  · " + item)
        print(f"\n共 {len(issues)} 条，逐条看图确认。")
    else:
        print("  无 console 报错、无资源缺失、无横向溢出")


if __name__ == "__main__":
    main()
