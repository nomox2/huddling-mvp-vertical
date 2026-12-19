#!/bin/zsh
# 앱 만들기: ./build.sh      계산 테스트만: ./build.sh test
set -e
cd "$(dirname "$0")"
mkdir -p .build

# Command Line Tools에 남은 옛 module.modulemap이 충돌하는 문제를 피한다 (시스템 파일은 건드리지 않음).
: > .build/empty.modulemap
cat > .build/vfs.yaml <<YAML
{ "version": 0, "case-sensitive": "false", "roots": [ {
    "type": "file",
    "name": "/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap",
    "external-contents": "$PWD/.build/empty.modulemap" } ] }
YAML
FLAGS=(-vfsoverlay .build/vfs.yaml -parse-as-library -swift-version 5)

swiftc $FLAGS -o .build/tests Sources/Reminder.swift Tests/ReminderTests.swift
.build/tests
[[ "$1" == "test" ]] && exit 0

# 애플 실리콘과 인텔 Mac 둘 다에서 돌도록 만들어 하나로 합친다.
for arch in arm64 x86_64; do
    swiftc -O $FLAGS -target $arch-apple-macos14.0 -o .build/ReminderVertical-$arch Sources/*.swift
done

# 새 앱을 다 만든 다음에 바꾼다. 중간에 실패하면 쓰던 앱이 그대로 남는다.
NAME=ReminderVertical
APP=$NAME.app
NEW=.build/$APP
rm -rf "$NEW"
mkdir -p "$NEW/Contents/MacOS"
lipo -create -output "$NEW/Contents/MacOS/$NAME" .build/$NAME-arm64 .build/$NAME-x86_64
cp Resources/Info.plist "$NEW/Contents/"
mkdir -p "$NEW/Contents/Resources"
cp -R Resources/delivery Resources/AppIcon.icns "$NEW/Contents/Resources/"
codesign --force --sign - "$NEW"

# 이전 앱이 예약한 알림은 새 앱이 취소할 수 없으므로, 바꾸기 전에 이전 앱이 직접 취소하게 한다.
OLD="$APP/Contents/MacOS/$NAME"
REOPEN=
if [[ -f "$OLD" ]]; then
    if grep -q -- "--cancel-scheduled-alerts" "$OLD"; then
        pkill -x "$NAME" && sleep 1 || true
        REOPEN=1
        "$OLD" --cancel-scheduled-alerts || { open "$APP"; echo "이전 알림을 취소하지 못해서 앱을 바꾸지 않았어요."; exit 1; }
    else
        echo "이전 앱에는 알림 취소 기능이 없어요. 예전 알림이 남을 수 있어요."
    fi
fi
rm -rf "$APP"
mv "$NEW" "$APP"
echo "완성: $PWD/$APP"
# 새 앱이 켜지면서 저장된 할 일의 알림을 다시 예약한다.
if [[ -n "$REOPEN" ]]; then open "$APP"; fi
