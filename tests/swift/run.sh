#!/bin/bash
# InboundCommand.swift 와 검사 파일만 묶어 컴파일·실행한다(앱 전체·포트·권한 불필요).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -o "$OUT/ping_test" \
  "$ROOT/MacHelper/Sources/InboundCommand.swift" \
  "$ROOT/tests/swift/main.swift"
"$OUT/ping_test"
