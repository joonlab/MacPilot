#!/bin/bash
# 필요한 소스 파일과 검사 파일만 묶어 컴파일·실행한다(앱 전체·포트·권한 불필요).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="$ROOT/MacHelper/Sources"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

echo "# ping/pong"
swiftc -o "$OUT/ping_test" \
  "$SRC/InboundCommand.swift" \
  "$ROOT/tests/swift/main.swift"
"$OUT/ping_test"

echo "# PIN 페어링"
swiftc -o "$OUT/pair_test" \
  "$SRC/PinThrottle.swift" \
  "$SRC/Pairing.swift" \
  "$SRC/PairForm.swift" \
  "$ROOT/tests/swift/pair/main.swift"
"$OUT/pair_test"

echo "# WebSocket Origin"
swiftc -o "$OUT/origin_test" \
  "$SRC/OriginCheck.swift" \
  "$ROOT/tests/swift/origin/main.swift"
"$OUT/origin_test"
