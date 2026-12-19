#!/usr/bin/env python3
"""构建键盘输入法词库二进制（P1 九宫格拼音内核）。

输入（均为 MIT 开源数据，构建期下载，不随仓库分发原始 txt）：
  --pinyin   mozillazg/pinyin-data        pinyin.txt        单字读音
  --phrase   mozillazg/phrase-pinyin-data large_pinyin.txt  词组读音（含音调）
  --freq     fxsjy/jieba                  jieba/dict.txt    词频（word freq pos）

输出（写入 --out 目录，随 KeyboardExtension 打包）：
  ime_single.bin  单字表   "JPS2" | count u32 | offsets u32[count+1] | entries
                    entry: pyLen u8, py, charCount u16, charCount × (chLen u8, ch, freq u32)
  ime_words.bin   词组表   "JPW2" | count u32 | offsets u32[count+1] | entries
                    按 (flat 拼音, 带 ' 拼音, freq 降序) 排序
                    entry: pyLen u8, py(带 '), wordLen u8, word, freq u32
  ime_words.idx   开放寻址 hash：pinyin(带 ') → (entryIndex, count)
                    "JPI1" | mask u32 | slots (hash u32, entry u32, count u16)
  ime_prefix.bin  短前缀（1~3 字母）Top 词表，避免极短前缀扫描过多
                    "JPP1" | count u32 | entries: len u8, prefix, n u8, n × entryIndex u32

用法示例：
  python3 tools/build_ime_dict.py \
      --pinyin  ../../imedata/pinyin_data.txt \
      --phrase  ../../imedata/large_pinyin.txt \
      --freq    ../../imedata/jieba_dict.txt \
      --out     KeyboardExtension/Resources
"""
import argparse
import os
import re
import struct
import unicodedata

MAX_WORDS = 100000
MAX_CHARS_PER_SYLLABLE = 48
PREFIX_MAX_LEN = 3
PREFIX_TOP_K = 12


def norm_pinyin(raw: str) -> str:
    """带调拼音 → 纯小写 ASCII 拼音；ü → v，弃用无法归一的读音。"""
    s = raw.strip()
    if not s:
        return ""
    for a, b in (("ü", "v"), ("ǖ", "v"), ("ǘ", "v"), ("ǚ", "v"), ("ǜ", "v"),
                 ("Ü", "v"), ("ê", "e"), ("Ê", "e")):
        s = s.replace(a, b)
    s = unicodedata.normalize("NFD", s)
    s = "".join(ch for ch in s if not unicodedata.combining(ch))
    s = s.lower()
    if not re.fullmatch(r"[a-z]{1,6}", s):
        return ""
    return s


def load_chars(path):
    table = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            m = re.match(r"U\+([0-9A-Fa-f]+):\s*([^#]+)", line)
            if not m:
                continue
            ch = chr(int(m.group(1), 16))
            if not ("\u4e00" <= ch <= "\u9fff"):
                continue
            reads = [norm_pinyin(x) for x in m.group(2).split(",")]
            reads = [r for r in dict.fromkeys(reads) if r]
            if reads:
                table[ch] = reads
    return table


def load_phrases(path):
    table = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#") or ": " not in line:
                continue
            word, py = line.split(": ", 1)
            pys = [norm_pinyin(x) for x in py.split()]
            if len(pys) == len(word) and all(pys):
                table[word] = pys
    return table


def load_freq(path):
    table = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            parts = line.split()
            if len(parts) < 2:
                continue
            try:
                freq = int(parts[1])
            except ValueError:
                continue
            word = parts[0]
            if word not in table or freq > table[word]:
                table[word] = freq
    return table


def is_cjk(word):
    return all("\u4e00" <= ch <= "\u9fff" for ch in word)


def fnv1a(data: bytes) -> int:
    h = 0x811C9DC5
    for b in data:
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return h or 1


def build(words, chars, out_dir):
    # ---- 单字表 ----
    # syllable -> [(char, freq)]
    by_syllable = {}
    char_freq = {}
    for ch in chars:
        f = words.get(ch, 0)
        for syl in chars[ch]:
            if f > 0:
                char_freq[ch] = f
            by_syllable.setdefault(syl, []).append(ch)

    syllables = sorted(by_syllable.keys())
    single_entries = []
    for syl in syllables:
        items = sorted(by_syllable[syl], key=lambda c: (-words.get(c, 0), c))
        items = items[:MAX_CHARS_PER_SYLLABLE]
        py = syl.encode("utf-8")
        buf = bytearray()
        buf += struct.pack("<B", len(py)) + py
        buf += struct.pack("<H", len(items))
        for ch in items:
            cb = ch.encode("utf-8")
            buf += struct.pack("<B", len(cb)) + cb + struct.pack("<I", words.get(ch, 0))
        single_entries.append(bytes(buf))

    single_offsets = [0]
    for e in single_entries:
        single_offsets.append(single_offsets[-1] + len(e))
    single_data_start = 4 + 4 + 4 * (len(single_entries) + 1)
    out = bytearray()
    out += b"JPS2"
    out += struct.pack("<I", len(single_entries))
    for off in single_offsets:
        out += struct.pack("<I", off)
    out += b"".join(single_entries)
    with open(os.path.join(out_dir, "ime_single.bin"), "wb") as fh:
        fh.write(out)
    print(f"ime_single.bin: {len(syllables)} syllables, {len(out)} bytes")

    # ---- 词组表 ----
    rows = []  # (word, pinyin syllables, freq)
    phrases = LOADED["phrases"]
    char_read = chars
    for word, freq in words.items():
        if not (2 <= len(word) <= 4) or not is_cjk(word):
            continue
        pys = phrases.get(word)
        if pys is None:
            pys = []
            ok = True
            for ch in word:
                r = char_read.get(ch)
                if r and len(r) == 1:
                    pys.append(r[0])
                else:
                    ok = False
                    break
            if not ok:
                continue
        rows.append((word, pys, freq))
    rows.sort(key=lambda r: -r[2])
    rows = rows[:MAX_WORDS]
    # 排序：flat 拼音 → 带 ' 拼音 → 频次降序（同 key 的词连续，便于 hash 存 count）
    records = []
    for word, pys, freq in rows:
        key = "'".join(pys)
        flat = "".join(pys)
        records.append((flat, key, word, freq))
    records.sort(key=lambda r: (r[0], r[1], -r[3]))

    word_entries = []
    for flat, key, word, freq in records:
        kb = key.encode("utf-8")
        wb = word.encode("utf-8")
        word_entries.append(struct.pack("<B", len(kb)) + kb + struct.pack("<B", len(wb)) + wb + struct.pack("<I", freq))
    offsets = [0]
    for e in word_entries:
        offsets.append(offsets[-1] + len(e))
    wout = bytearray()
    wout += b"JPW2"
    wout += struct.pack("<I", len(word_entries))
    for off in offsets:
        wout += struct.pack("<I", off)
    wout += b"".join(word_entries)
    with open(os.path.join(out_dir, "ime_words.bin"), "wb") as fh:
        fh.write(wout)
    print(f"ime_words.bin: {len(word_entries)} words, {len(wout)} bytes")

    # ---- 词组 hash 索引 ----
    slot_count = 16
    while slot_count * 0.7 < len(records):
        slot_count <<= 1
    mask = slot_count - 1
    slots = [None] * slot_count  # (hash, entryIndex, count)
    i = 0
    while i < len(records):
        j = i
        key = records[i][1]
        while j < len(records) and records[j][1] == key:
            j += 1
        h = fnv1a(key.encode("utf-8"))
        pos = h & mask
        while slots[pos] is not None:
            pos = (pos + 1) & mask
        slots[pos] = (h, i, j - i)
        i = j
    iout = bytearray()
    iout += b"JPI1"
    iout += struct.pack("<I", mask)
    for slot in slots:
        if slot is None:
            iout += struct.pack("<IIH2x", 0, 0, 0)
        else:
            iout += struct.pack("<IIH2x", slot[0], slot[1], slot[2])
    with open(os.path.join(out_dir, "ime_words.idx"), "wb") as fh:
        fh.write(iout)
    print(f"ime_words.idx: {slot_count} slots, {len(iout)} bytes")

    # ---- 短前缀 Top 词表 ----
    pref = {}
    for idx, (flat, key, word, freq) in enumerate(records):
        for L in range(1, min(PREFIX_MAX_LEN, len(flat)) + 1):
            p = flat[:L]
            lst = pref.setdefault(p, [])
            if len(lst) < PREFIX_TOP_K * 2:
                lst.append((freq, idx))
    pout = bytearray()
    keys = sorted(pref.keys())
    pout += b"JPP1"
    pout += struct.pack("<I", len(keys))
    for p in keys:
        lst = sorted(pref[p], key=lambda x: -x[0])[:PREFIX_TOP_K]
        pb = p.encode("ascii")
        pout += struct.pack("<B", len(pb)) + pb + struct.pack("<B", len(lst))
        for freq, idx in lst:
            pout += struct.pack("<I", idx)
    with open(os.path.join(out_dir, "ime_prefix.bin"), "wb") as fh:
        fh.write(pout)
    print(f"ime_prefix.bin: {len(keys)} prefixes, {len(pout)} bytes")


LOADED = {}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pinyin", required=True)
    ap.add_argument("--phrase", required=True)
    ap.add_argument("--freq", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    chars = load_chars(args.pinyin)
    phrases = load_phrases(args.phrase)
    freq = load_freq(args.freq)
    LOADED["phrases"] = phrases
    os.makedirs(args.out, exist_ok=True)
    print(f"loaded chars={len(chars)} phrases={len(phrases)} freq={len(freq)}")
    build(freq, chars, args.out)


if __name__ == "__main__":
    main()
