#!/usr/bin/env bash
# 把 skills/<name> 打成 dist/<name>.skill（本质是 zip，根目录为 <name>/）
# 用法：./skills/package.sh ios-app-pipeline
set -euo pipefail

name="${1:-}"
if [[ -z "$name" ]]; then
  echo "用法: $0 <skill-name>" >&2
  echo "可用:" >&2
  ls -1 "$(dirname "$0")" | grep -v '^README.md$' | grep -v '^package.sh$' | sed 's/^/  /' >&2
  exit 2
fi

root="$(cd "$(dirname "$0")" && pwd)"
src="$root/$name"
repo="$(dirname "$root")"
out_dir="$repo/dist"

[[ -f "$src/SKILL.md" ]] || { echo "找不到 $src/SKILL.md" >&2; exit 1; }

mkdir -p "$out_dir"
rm -f "$out_dir/$name.skill"

# -y 保留符号链接本身，-r 递归；在 skills/ 下执行，保证根目录是 <name>/
cd "$root"
zip -q -r -y "$out_dir/$name.skill" "$name" \
  -x "*/__pycache__/*" "*/.DS_Store" "*.pyc"

echo "已生成 $out_dir/$name.skill"
unzip -l "$out_dir/$name.skill" | tail -3
