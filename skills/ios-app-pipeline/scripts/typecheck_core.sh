#!/usr/bin/env bash
# 在 Linux 上对纯逻辑层做类型检查（不能替代真机编译，但能提前抓掉类型错误）。
#
#   bash typecheck_core.sh MyApp/Core/*.swift
#
# 会：
#   1. 用 assets/CryptoKitStub.swift 造一个临时 CryptoKit 模块
#   2. 自动跳过 import UIKit / SwiftUI / Security / ImageIO / PhotosUI 的文件
#   3. 若代码引用 argon2，自动补一个 C 函数声明桩
set -uo pipefail

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STUB_SRC="$SKILL_DIR/assets/CryptoKitStub.swift"

SWIFTC="${SWIFTC:-}"
if [ -z "$SWIFTC" ]; then
  if command -v swiftc >/dev/null 2>&1; then
    SWIFTC=swiftc
  elif [ -x /opt/swift/usr/bin/swiftc ]; then
    SWIFTC=/opt/swift/usr/bin/swiftc
  else
    echo "找不到 swiftc。装一个 Linux 版 Swift 工具链，或用 SWIFTC=/path/to/swiftc 指定。" >&2
    exit 2
  fi
fi

if [ "$#" -eq 0 ]; then
  echo "用法：bash typecheck_core.sh [--shim 缺失符号桩.swift] <源文件...>" >&2
  exit 2
fi

# 可选：--shim 指向一个只含声明的文件，用来补上「被跳过的文件里定义的类型」
SHIMS=()
ARGS=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --shim) SHIMS+=("$2"); shift 2 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
set -- "${ARGS[@]}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 1) CryptoKit 模块
"$SWIFTC" -emit-module -module-name CryptoKit \
  -emit-module-path "$TMP/CryptoKit.swiftmodule" \
  -suppress-warnings "$STUB_SRC" 2>"$TMP/stub.log" || {
  echo "桩模块编译失败（技能本身的问题）：" >&2
  cat "$TMP/stub.log" >&2
  exit 2
}

# 2) 过滤文件
KEEP=()
SKIP=()
USE_ARGON2=0
for f in "$@"; do
  if [ ! -f "$f" ]; then
    echo "跳过（不存在）：$f" >&2
    continue
  fi
  # 有 canImport(...) 降级分支的文件照常检查，只有「硬依赖」iOS 框架的才跳过
  SKIPPED_FW=""
  for fw in UIKit SwiftUI PhotosUI ImageIO Security AVFoundation UniformTypeIdentifiers CoreImage; do
    if grep -qE "^import[[:space:]]+$fw" "$f" && ! grep -q "canImport($fw)" "$f"; then
      SKIPPED_FW="$fw"
      break
    fi
  done
  if [ -n "$SKIPPED_FW" ]; then
    SKIP+=("$(basename "$f")")
    continue
  fi
  if grep -q 'argon2' "$f"; then USE_ARGON2=1; fi
  KEEP+=("$f")
done

if [ "${#SKIP[@]}" -gt 0 ]; then
  echo "跳过（依赖 iOS 框架）：${SKIP[*]}"
fi
if [ "${#KEEP[@]}" -eq 0 ]; then
  echo "没有可检查的文件。" >&2
  exit 1
fi

# 3) argon2 C 桩
if [ "$USE_ARGON2" -eq 1 ]; then
  cat > "$TMP/Argon2Shim.swift" <<'EOF'
import Foundation
// 仅供类型检查：真实实现在 Vendor/argon2 里，由桥接头暴露给 Swift
@discardableResult
func argon2id_hash_raw(_ t_cost: UInt32, _ m_cost: UInt32, _ parallelism: UInt32,
                       _ pwd: UnsafeRawPointer?, _ pwdlen: Int,
                       _ salt: UnsafeRawPointer?, _ saltlen: Int,
                       _ hash: UnsafeMutableRawPointer?, _ hashlen: Int) -> Int32 { 0 }
let ARGON2_OK: Int32 = 0
let ARGON2_VERSION_13: UInt32 = 0x13
EOF
  KEEP+=("$TMP/Argon2Shim.swift")
fi

# 4) 用户自带的符号桩
for s in "${SHIMS[@]:-}"; do
  [ -n "$s" ] && [ -f "$s" ] && KEEP+=("$s")
done

echo "检查 ${#KEEP[@]} 个文件……"
"$SWIFTC" -typecheck -swift-version 5 -I "$TMP" -suppress-warnings "${KEEP[@]}" 2>&1 | tee "$TMP/out.log"
RC=${PIPESTATUS[0]}
if [ "$RC" -eq 0 ]; then
  echo "✓ 类型检查通过（注意：未覆盖 UIKit/SwiftUI 层，真机行为仍需 CI 验证）"
else
  echo "✗ 有类型错误，先修完再推 CI"
  if grep -q "cannot find .* in scope" "$TMP/out.log"; then
    echo
    echo "提示：部分「cannot find」来自被跳过的文件（定义了 UIKit 依赖的公共类型）。"
    echo "      两个办法：把纯逻辑与 UIKit 拆开；或用 --shim missing.swift 补上声明。"
  fi
fi
exit "$RC"
