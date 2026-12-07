#!/usr/bin/env python3
"""校验 ipa：结构、bundle id、版本、最低系统、架构、体积、签名残留。

    python3 verify_ipa.py dist/MyApp.ipa --expect-bundle-id com.you.myapp
"""
from __future__ import annotations

import argparse
import hashlib
import plistlib
import struct
import sys
import zipfile
from pathlib import Path

CPU_NAMES = {
    7: "i386", 0x01000007: "x86_64",
    12: "arm", 0x0100000C: "arm64",
    0x0200000C: "arm64_32",
}


def macho_archs(data: bytes) -> list[str]:
    if len(data) < 8:
        return []
    magic = struct.unpack(">I", data[:4])[0]
    if magic in (0xCAFEBABE, 0xCAFEBABF):
        n = struct.unpack(">I", data[4:8])[0]
        out = []
        for i in range(min(n, 8)):
            off = 8 + i * 20
            if len(data) < off + 20:
                break
            cputype = struct.unpack(">i", data[off:off + 4])[0]
            out.append(CPU_NAMES.get(cputype & 0xFFFFFFFF, hex(cputype)))
        return out
    for m, endian in ((0xFEEDFACF, ">"), (0xFEEDFACE, ">"), (0xCFFAEDFE, "<"), (0xCEFAEDFE, "<")):
        if magic == m:
            cputype = struct.unpack(endian + "i", data[4:8])[0]
            return [CPU_NAMES.get(cputype & 0xFFFFFFFF, hex(cputype))]
    return []


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("ipa")
    ap.add_argument("--expect-bundle-id", default=None)
    ap.add_argument("--min-size-kb", type=int, default=200)
    args = ap.parse_args()

    path = Path(args.ipa).expanduser().resolve()
    if not path.is_file():
        sys.exit(f"文件不存在：{path}")

    problems: list[str] = []
    notes: list[str] = []

    with zipfile.ZipFile(path) as zf:
        names = zf.namelist()
        apps = {n.split("/")[1] for n in names if n.startswith("Payload/") and n.count("/") > 1}
        apps = {a for a in apps if a.endswith(".app")}
        if not apps:
            sys.exit("不是合法 ipa：缺少 Payload/*.app 结构")
        app_dir = f"Payload/{sorted(apps)[0]}/"
        app_name = sorted(apps)[0]

        info_name = app_dir + "Info.plist"
        if info_name not in names:
            sys.exit("ipa 内缺少 Info.plist")
        info = plistlib.loads(zf.read(info_name))

        exe_name = info.get("CFBundleExecutable") or app_name[:-4]
        exe_path = app_dir + exe_name
        archs: list[str] = []
        if exe_path in names:
            with zf.open(exe_path) as fh:
                archs = macho_archs(fh.read(4096))
        else:
            problems.append(f"可执行文件缺失：{exe_path}")

        has_codesig = any(n.startswith(app_dir + "_CodeSignature/") for n in names)
        junk = [n for n in names if n.endswith(".DS_Store") or "xcuserdata" in n or "__MACOSX" in n]
        file_count = sum(1 for n in names if not n.endswith("/"))

    bundle_id = info.get("CFBundleIdentifier", "?")
    short_ver = info.get("CFBundleShortVersionString", "?")
    build_ver = info.get("CFBundleVersion", "?")
    min_os = info.get("MinimumOSVersion", "?")
    size_mb = path.stat().st_size / 1024 / 1024
    sha = hashlib.sha256(path.read_bytes()).hexdigest()

    if args.expect_bundle_id and bundle_id != args.expect_bundle_id:
        problems.append(f"bundle id 不符：实际 {bundle_id}，期望 {args.expect_bundle_id}")
    if path.stat().st_size < args.min_size_kb * 1024:
        problems.append(f"体积异常小（{path.stat().st_size / 1024:.0f} KB），可能是空包")
    if "arm64" not in archs:
        problems.append(f"不含 arm64 架构（实际：{archs or '未知'}）—— 真机装不上")
    if has_codesig:
        notes.append("包含 _CodeSignature：若安装报签名冲突，去掉重签步骤再打包")
    if junk:
        problems.append(f"包内有多余文件：{junk[:3]}")

    print("── ipa 校验 ─────────────────────────────")
    print(f"  文件      {path}")
    print(f"  体积      {size_mb:.2f} MB / {file_count} 个文件")
    print(f"  Bundle ID {bundle_id}")
    print(f"  版本      {short_ver} ({build_ver})")
    print(f"  最低系统  iOS {min_os}")
    print(f"  架构      {', '.join(archs) or '未知'}")
    print(f"  SHA-256   {sha}")
    print("────────────────────────────────────────")

    for note in notes:
        print(f"  提示：{note}")
    if problems:
        print("\n✗ 不通过：")
        for p in problems:
            print("  · " + p)
        sys.exit(1)
    print("✓ 通过")


if __name__ == "__main__":
    main()
