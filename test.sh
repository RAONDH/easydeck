#!/bin/zsh
# EasyDeck 맥 자동 점검: ./test.sh
#  - 임시 폴더에 컴파일하고, 임시 자료 폴더(EASYDECK_DATA_DIR)로 자체 점검(EASYDECK_SELFTEST)을 돌림
#  - 실제 profile.json·아이콘·설치된 앱은 건드리지 않음
#  - 하나라도 실패하면 끝 코드 1
set -e
cd "$(dirname "$0")"

TMP=$(mktemp -d -t easydeck-test)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/data"

echo "▶ 컴파일"
swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" -o "$TMP/EasyDeck" Sources/*.swift

echo "▶ 스크립트 문법"
zsh -n build.sh && zsh -n test.sh && bash -n Tools/make_signing_cert.sh && echo "✅ build.sh · test.sh · make_signing_cert.sh"

echo "▶ 자체 점검"
set +e
EASYDECK_SELFTEST=1 EASYDECK_DATA_DIR="$TMP/data" "$TMP/EasyDeck" &
PID=$!
# 120초 안에 끝나지 않으면 멈춘 것으로 보고 실패
( sleep 120; kill -9 $PID 2>/dev/null ) &
WATCH=$!
wait $PID
CODE=$?
kill $WATCH 2>/dev/null
set -e
if [ $CODE -ne 0 ]; then
  echo "❌ 자체 점검 실패 (끝 코드 $CODE)"
  exit 1
fi
