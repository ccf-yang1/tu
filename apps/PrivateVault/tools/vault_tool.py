#!/usr/bin/env python3
"""
PrivateVault 电脑端紧急解密工具

用途：当 App 打不开（换机、系统故障、忘了怎么操作），但你还留着
备份文件或整机提取出的容器目录时，用它在电脑上把照片解出来。

它读的是 App 写出的同一套格式，所以格式一旦改动，两边必须同步：

  密码 KEK  = Argon2id(NFC(密码), salt, t, m, p, 32)
              → HKDF-SHA256(salt = vaultID, info = "pvlt-kek-password-v1")
  DEK       = AES-256-GCM 解 header.slots.password.wrapped
              AAD = "pvlt-wrap-v1|{vaultID}|password"
  文件子密钥 = HKDF-SHA256(ikm = DEK, salt = fileID, info = "pvlt-file-v1")
  块 nonce   = 0x00000000 || u64be(块序号)
  块 AAD     = 文件头40字节 || u32be(块序号) || u8(是否末块)

用法：
  python3 vault_tool.py info    <Vault目录>
  python3 vault_tool.py list    <Vault目录> --password 'xxx'
  python3 vault_tool.py decrypt <Vault目录> --password 'xxx' --out ./photos
  python3 vault_tool.py backup  <x.vault>  --password '导出密码' --out ./photos
"""

import argparse
import base64
import json
import os
import struct
import sys
import unicodedata

try:
    from argon2.low_level import hash_secret_raw, Type
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.kdf.hkdf import HKDF
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
except ImportError:
    sys.exit("缺少依赖：pip3 install argon2-cffi cryptography")

MAGIC_CONTAINER = b"PVLT"
MAGIC_BACKUP = b"PVBK"
MAGIC_ARCHIVE = b"PVAR"
HEADER_LEN = 40


# ---------------------------------------------------------------- 基础

def nfc(s: str) -> bytes:
    return unicodedata.normalize("NFC", s).encode("utf-8")


def hkdf(ikm: bytes, salt: bytes, info: bytes, length: int = 32) -> bytes:
    return HKDF(algorithm=hashes.SHA256(), length=length, salt=salt, info=info).derive(ikm)


def derive_kek(password: str, slot: dict, vault_id: str) -> bytes:
    p = slot["params"]
    raw = hash_secret_raw(
        secret=nfc(password),
        salt=base64.b64decode(slot["salt"]),
        time_cost=int(p["timeCost"]),
        memory_cost=int(p["memoryKiB"]),
        parallelism=int(p["parallelism"]),
        hash_len=32,
        type=Type.ID,
    )
    return hkdf(raw, vault_id.encode("utf-8"), b"pvlt-kek-password-v1")


def unwrap_dek(wrapped_b64: str, kek: bytes, vault_id: str) -> bytes:
    blob = base64.b64decode(wrapped_b64)
    nonce, data = blob[:12], blob[12:]
    aad = f"pvlt-wrap-v1|{vault_id}|password".encode("utf-8")
    return AESGCM(kek).decrypt(nonce, data, aad)


# ---------------------------------------------------------------- 容器

def read_header(f) -> dict:
    h = f.read(HEADER_LEN)
    if len(h) != HEADER_LEN or h[:4] != MAGIC_CONTAINER:
        raise ValueError("不是有效的 .pvlt 容器")
    version, alg, flags = struct.unpack(">HBB", h[4:8])
    file_id = h[8:24]
    chunk_size, chunk_count = struct.unpack(">II", h[24:32])
    plain_len = struct.unpack(">Q", h[32:40])[0]
    return dict(version=version, alg=alg, flags=flags, file_id=file_id,
                chunk_size=chunk_size, chunk_count=chunk_count,
                plain_len=plain_len, raw=h)


def decrypt_container(f, dek: bytes, offset: int = 0, sink=None) -> bytes:
    if offset:
        f.seek(offset)
    meta = read_header(f)
    key = hkdf(dek, meta["file_id"], b"pvlt-file-v1")
    aes = AESGCM(key)
    out = bytearray()
    total = 0

    for i in range(meta["chunk_count"]):
        last = (i == meta["chunk_count"] - 1)
        plen = (meta["plain_len"] - i * meta["chunk_size"]) if last else meta["chunk_size"]
        sealed = f.read(plen + 16)
        if len(sealed) != plen + 16:
            raise ValueError(f"第 {i} 块被截断")
        nonce = b"\x00" * 4 + struct.pack(">Q", i)
        aad = meta["raw"] + struct.pack(">I", i) + (b"\x01" if last else b"\x00")
        plain = aes.decrypt(nonce, sealed, aad)
        total += len(plain)
        if sink:
            sink.write(plain)
        else:
            out += plain

    if total != meta["plain_len"]:
        raise ValueError("长度校验失败")
    return bytes(out)


# ---------------------------------------------------------------- 保险库

def load_vault(vault_dir: str) -> dict:
    path = os.path.join(vault_dir, "header.json")
    if not os.path.exists(path):
        sys.exit(f"找不到 {path}")
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def open_vault(vault_dir: str, password: str) -> bytes:
    header = load_vault(vault_dir)
    slot = header["slots"]["password"]
    kek = derive_kek(password, slot, header["vaultID"])
    try:
        return unwrap_dek(slot["wrapped"], kek, header["vaultID"])
    except Exception:
        sys.exit("密码不正确，或 header.json 已被篡改")


def cmd_info(args):
    h = load_vault(args.vault_dir)
    print(f"格式版本 : {h['format']}")
    print(f"vaultID  : {h['vaultID']}")
    p = h["slots"]["password"]
    print(f"KDF      : {p['alg']} t={p['params']['timeCost']} "
          f"m={p['params']['memoryKiB']}KiB p={p['params']['parallelism']}")
    pat = h["slots"].get("pattern")
    print(f"图案锁   : {'已启用（绑定钥匙串，电脑端无法解开）' if pat else '未启用'}")
    print("注意：图案槽绑定本机钥匙串，本工具只支持用密码解密。")


def cmd_list(args):
    dek = open_vault(args.vault_dir, args.password)
    idx_path = os.path.join(args.vault_dir, "index.pvlt")
    with open(idx_path, "rb") as f:
        idx = json.loads(decrypt_container(f, dek))
    photos = [p for p in idx["photos"] if not p.get("deletedAt")]
    print(f"共 {len(photos)} 张（不含回收站）")
    for p in sorted(photos, key=lambda x: x["importedAt"], reverse=True)[:50]:
        print(f"  {p['id'][:8]}  {p.get('originalName') or '-':<28} "
              f"{p['byteSize']/1024:.0f} KB  {p['pixelWidth']}x{p['pixelHeight']}")
    if len(photos) > 50:
        print(f"  …其余 {len(photos)-50} 张略")


def cmd_decrypt(args):
    dek = open_vault(args.vault_dir, args.password)
    idx_path = os.path.join(args.vault_dir, "index.pvlt")
    with open(idx_path, "rb") as f:
        idx = json.loads(decrypt_container(f, dek))

    os.makedirs(args.out, exist_ok=True)
    photos = [p for p in idx["photos"] if not p.get("deletedAt")]
    ok = fail = 0
    for n, p in enumerate(photos, 1):
        src = os.path.join(args.vault_dir, "media", f"{p['id']}.pvlt")
        if not os.path.exists(src):
            print(f"  ! 缺失 {p['id'][:8]}")
            fail += 1
            continue
        name = p.get("originalName") or f"{p['id']}.heic"
        stem, ext = os.path.splitext(name)
        target = os.path.join(args.out, f"{stem}_{p['id'][:8]}{ext}")
        try:
            with open(src, "rb") as f, open(target, "wb") as out:
                decrypt_container(f, dek, sink=out)
            ok += 1
            if n % 50 == 0:
                print(f"  … {n}/{len(photos)}")
        except Exception as e:
            print(f"  ! {p['id'][:8]} 解密失败：{e}")
            fail += 1

    print(f"完成：成功 {ok} 张，失败 {fail} 张 → {args.out}")


# ---------------------------------------------------------------- 备份包

def cmd_backup(args):
    with open(args.file, "rb") as f:
        head = f.read(HEADER_LEN)
        if head[:4] != MAGIC_BACKUP:
            sys.exit("不是有效的 .vault 备份文件")
        salt = head[8:24]
        t, m, p, _ = struct.unpack(">IIII", head[24:40])

        raw = hash_secret_raw(nfc(args.password), salt, time_cost=t, memory_cost=m,
                              parallelism=p, hash_len=32, type=Type.ID)
        key = hkdf(raw, salt, b"pvlt-backup-key-v1")

        try:
            archive = decrypt_container(f, key, offset=HEADER_LEN)
        except Exception:
            sys.exit("导出密码不正确，或备份文件已损坏")

    if archive[:4] != MAGIC_ARCHIVE:
        sys.exit("归档格式不正确")

    count = struct.unpack(">I", archive[6:10])[0]
    pos = 10
    os.makedirs(args.out, exist_ok=True)
    ok = 0

    for _ in range(count):
        meta_len = struct.unpack(">I", archive[pos:pos + 4])[0]; pos += 4
        meta = json.loads(archive[pos:pos + meta_len]); pos += meta_len
        thumb_len = struct.unpack(">I", archive[pos:pos + 4])[0]; pos += 4
        pos += thumb_len
        media_len = struct.unpack(">I", archive[pos:pos + 4])[0]; pos += 4
        media = archive[pos:pos + media_len]; pos += media_len

        name = meta.get("originalName") or f"{meta['id']}.heic"
        stem, ext = os.path.splitext(name)
        target = os.path.join(args.out, f"{stem}_{meta['id'][:8]}{ext}")
        with open(target, "wb") as out:
            out.write(media)
        ok += 1

    print(f"完成：从备份解出 {ok} 张 → {args.out}")


# ---------------------------------------------------------------- 入口

def main():
    ap = argparse.ArgumentParser(description="PrivateVault 紧急解密工具")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p1 = sub.add_parser("info", help="查看保险库基本信息")
    p1.add_argument("vault_dir")
    p1.set_defaults(func=cmd_info)

    p2 = sub.add_parser("list", help="列出照片")
    p2.add_argument("vault_dir")
    p2.add_argument("--password", required=True)
    p2.set_defaults(func=cmd_list)

    p3 = sub.add_parser("decrypt", help="解密全部照片")
    p3.add_argument("vault_dir")
    p3.add_argument("--password", required=True)
    p3.add_argument("--out", default="./photos")
    p3.set_defaults(func=cmd_decrypt)

    p4 = sub.add_parser("backup", help="解开 .vault 备份包")
    p4.add_argument("file")
    p4.add_argument("--password", required=True)
    p4.add_argument("--out", default="./photos")
    p4.set_defaults(func=cmd_backup)

    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
