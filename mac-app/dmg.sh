#!/bin/zsh
# 설치 파일 만들기: ./build.sh로 앱을 만든 다음 ./dmg.sh
set -e
cd "$(dirname "$0")"
APP=ReminderVertical.app
codesign --verify --strict "$APP"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
OUT=dist/todo-baedal-$VERSION.dmg
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

ditto --norsrc --noextattr --noqtn "$APP" "$STAGE/할일배달부.app"
ln -s /Applications "$STAGE/응용 프로그램"
cat > "$STAGE/처음 여는 방법.txt" <<'TXT'
할일배달부 설치하기 (macOS 14 이상)

1. "할일배달부"를 "응용 프로그램" 폴더로 끌어다 놓아요.
2. 응용 프로그램 폴더에서 할일배달부를 두 번 눌러요.
   Apple 서명이 없는 앱이라 처음에는 열 수 없다는 안내가 나와요. "완료"를 눌러 닫아요.
   ("휴지통으로 이동"은 누르지 마세요.)
3. 시스템 설정 > 개인정보 보호 및 보안을 열고, 아래로 내려서 "그래도 열기"를 눌러요.
4. 화면 맨 위 메뉴바에 오토바이 아이콘이 보이면 끝이에요. 아이콘을 눌러 할 일을 적어요.
   Dock에는 나타나지 않아요.

이 앱은 배달앱을 패러디한 작품으로, 특정 배달앱과 관련이 없습니다.
TXT

mkdir -p dist
hdiutil create -quiet -ov -volname "할일배달부" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$OUT"
hdiutil verify -quiet "$OUT"
echo "완성: $PWD/$OUT"
