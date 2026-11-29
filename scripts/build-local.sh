#!/usr/bin/env bash
# 本地构建一个 v3 版本，用来在推 CI 之前先验证参数/兼容性。
#
#   ./scripts/build-local.sh              # 编 main
#   ./scripts/build-local.sh v26.11.9     # 编指定 tag
#   GOOS=windows GOARCH=amd64 ./scripts/build-local.sh   # 交叉编译
#
set -euo pipefail

REF="${1:-main}"
OUT="${OUT:-$(pwd)/dist}"
GOAMD64="${GOAMD64:-v3}"
HOST_GOOS="$(go env GOOS)"
HOST_GOARCH="$(go env GOARCH)"
TARGET_GOOS="${GOOS:-$HOST_GOOS}"
TARGET_GOARCH="${GOARCH:-$HOST_GOARCH}"
EXT=""
[ "$TARGET_GOOS" = "windows" ] && EXT=".exe"

command -v go >/dev/null 2>&1 || { echo "需要先安装 Go" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> clone XTLS/Xray-core @ ${REF}"
git clone --depth 1 --branch "$REF" https://github.com/XTLS/Xray-core.git "$WORK/upstream"

COMMIT="$(git -C "$WORK/upstream" rev-parse --short=12 HEAD)"
mkdir -p "$OUT"

echo "==> build ${TARGET_GOOS}/${TARGET_GOARCH} GOAMD64=${GOAMD64} commit=${COMMIT}"
(
  cd "$WORK/upstream"
  CGO_ENABLED=0 GOOS="$TARGET_GOOS" GOARCH="$TARGET_GOARCH" GOAMD64="$GOAMD64" \
    go build -o "${OUT}/xray${EXT}" \
      -trimpath -buildvcs=false -gcflags="all=-l=4" \
      -ldflags="-X github.com/xtls/xray-core/core.build=${COMMIT} -s -w -buildid=" \
      -v ./main
)

echo
echo "==> 产物: ${OUT}/xray${EXT}"
echo "==> 自检（需要 go）:"
go version -m "${OUT}/xray${EXT}" 2>/dev/null | grep -E 'GOAMD64|GOARCH|GOOS' || true

if [ "$TARGET_GOOS" = "$HOST_GOOS" ] && [ "$TARGET_GOARCH" = "$HOST_GOARCH" ]; then
  "${OUT}/xray${EXT}" version || true
fi
