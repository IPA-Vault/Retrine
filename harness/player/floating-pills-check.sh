#!/bin/sh
# Scenario 5: FloatingElementsUnit reversible suppression, title-row video/audio switch icon,
# video surface identity, view reuse/restoration, authoritative hide setting, and empty-strip
# cover restoration (real PlayerTitle.x + PlayerLyricLine.x + VideoSwitch.x + FireControl.m).
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SRC=${SRC:-$(cd "$HERE/../../tweak/Sources" && pwd)}
LOGOS=${THEOS:-$HOME/theos}/bin/logos.pl
OUT=$(mktemp -d "${TMPDIR:-/tmp}/player-floating-pills.XXXXXX")
trap 'rm -rf "$OUT"' EXIT
APP=$OUT/Check.app
mkdir -p "$APP/Contents/MacOS"
"$LOGOS" -c generator=internal "${PLAYER_TITLE_SOURCE:-$SRC/Redesigned/Player/PlayerTitle.x}" > "$OUT/PlayerTitle.m"
"$LOGOS" -c generator=internal "${PLAYER_LYRIC_LINE_SOURCE:-$SRC/Redesigned/Player/PlayerLyricLine.x}" > "$OUT/PlayerLyricLine.m"
"$LOGOS" -c generator=internal "${VIDEO_SWITCH_SOURCE:-$SRC/Shared/Player/VideoSwitch.x}" > "$OUT/VideoSwitch.m"
SDK=$(xcrun --sdk macosx --show-sdk-path)
xcrun clang -target $(uname -m)-apple-ios17.0-macabi -fobjc-arc -g -O0 -isysroot "$SDK" \
    -iframework "$SDK/System/iOSSupport/System/Library/Frameworks" \
    -I"$SRC" -I"$SRC/Redesigned/Player" -I"$SRC/Shared/Player" -I"$HERE" \
    -Wall -Wno-unused-parameter -Wno-deprecated-declarations \
    "$OUT/PlayerTitle.m" "$OUT/PlayerLyricLine.m" "$OUT/VideoSwitch.m" \
    "$HERE/floating-pills-check.m" \
    "$SRC/Redesigned/ContextMenu/FireControl.m" \
    "$SRC/Redesigned/Player/PlayerLyricFit.m" \
    "$SRC/Shared/Lyrics/KaraokeTiming.m" "$SRC/Shared/AdBlock/Protobuf.m" \
    "$SRC/Settings/SGPageStyle.m" "$SRC/Redesigned/Kit/SGRTokens.m" \
    "$SRC/Core/SGViewTree.m" "$SRC/Core/SGLocalize.m" "$HERE/../no-restart.m" \
    -framework UIKit -framework QuartzCore -framework CoreGraphics -framework Foundation \
    -o "$APP/Contents/MacOS/Check"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Check</string>
<key>CFBundleIdentifier</key><string>com.retrine.player.floatingpillscheck</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
codesign -f -s - "$APP" >/dev/null 2>&1
HARNESS_LYRIC_LINE=0 "$APP/Contents/MacOS/Check"
HARNESS_LYRIC_LINE=1 "$APP/Contents/MacOS/Check"
