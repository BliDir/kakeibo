#!/bin/sh
# Upgrade check on the iOS Simulator (B-09): installs an older release, gives it a populated
# store, installs the current build over it (as an App Store update would) and prints what the
# upgraded store holds. It fails if any expense, item, budget, template or alert differs from
# before the update, or if the app is no longer in calendar mode. Screenshots of both launches
# go to the output folder.
#
# Usage: scripts/upgrade-check.sh [old commit] [output folder]
#   old commit: the release to upgrade from (default 0a410e6, the last v1.0 commit on main;
#               428d4ee is the last v1.2 commit, before Payday Periods)
#   output folder: default ./build/upgrade-check
#
# The old app is given the store its version writes, from Packages/KakeiboStore/Tests/
# KakeiboStoreTests/Fixtures, and a receipt photo:
#   v2-store (v1.0): three November 2026 expenses, one with a photo
#   v3-store (v1.1, v1.2): two expenses, October and November budgets, the future-month
#                          template and a delivered 80% alert
# Runs on a temporary simulator, which is deleted at the end. Never touches a real iPhone.
set -eu

OLD=${1:-0a410e6}
OUT=${2:-build/upgrade-check}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUNDLE=com.blidir.kakeibo
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
WORK=$(mktemp -d)

UDID=$(xcrun simctl create "Kakeibo upgrade check" "iPhone 17")
cleanup() {
    xcrun simctl shutdown "$UDID" 2>/dev/null || true
    xcrun simctl delete "$UDID" 2>/dev/null || true
    git -C "$ROOT" worktree remove --force "$WORK/old" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT
xcrun simctl boot "$UDID"

build() { # <source folder> <derived data>
    (cd "$1" && xcodebuild build -scheme Kakeibo -configuration Debug \
        -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$2" -quiet)
}

echo "Building $OLD and the current tree…"
git -C "$ROOT" worktree add -q --detach "$WORK/old" "$OLD"
build "$WORK/old" "$WORK/dd-old"
build "$ROOT" "$WORK/dd-new"
APP=Build/Products/Debug-iphonesimulator/Kakeibo.app

# The old release, first launch (creates the store), then a populated store and a photo.
xcrun simctl install "$UDID" "$WORK/dd-old/$APP"
xcrun simctl launch "$UDID" "$BUNDLE" >/dev/null; sleep 4; xcrun simctl terminate "$UDID" "$BUNDLE"
SUPPORT="$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)/Library/Application Support"
if git -C "$ROOT" cat-file -e "$OLD:Packages/KakeiboStore/Sources/KakeiboStore/KakeiboSchemaV3.swift" 2>/dev/null; then
    STORE_NAME=v3-store PHOTO=5D1F8C2B-1C3E-4E6F-9021-2B3C4D5E6F01
else
    STORE_NAME=v2-store PHOTO=4C0E7B1A-0B2D-4D5E-8F10-1A2B3C4D5E01
fi
FIXTURE="$ROOT/Packages/KakeiboStore/Tests/KakeiboStoreTests/Fixtures/$STORE_NAME"
rm -f "$SUPPORT"/default.store*
for suffix in "" -shm -wal; do cp "$FIXTURE/Kakeibo.store$suffix" "$SUPPORT/default.store$suffix"; done
mkdir -p "$SUPPORT/Receipts"
sips -s format jpeg "$ROOT/UITests/sample-receipt.png" \
    --out "$SUPPORT/Receipts/$PHOTO.jpg" >/dev/null
xcrun simctl launch "$UDID" "$BUNDLE" >/dev/null; sleep 5
xcrun simctl io "$UDID" screenshot "$OUT/1-old-ledger.png" >/dev/null 2>&1
xcrun simctl terminate "$UDID" "$BUNDLE"

# Everything the user would miss, one row per line. Tables v1.0 does not have are left out.
dump() { # <store>
    for query in \
        "select 'expense', ZDAYKEY, ZSTORENAME, ZTOTALYEN, ZRECEIPTNUMBER, ZPHOTOFILENAME from ZEXPENSE order by 2, 3, 4" \
        "select 'item', ZNAME, ZPRICEYEN, ZPOSITION from ZLINEITEM order by 2, 3" \
        "select 'budget', ZMONTHKEY, ZBUDGETYEN, ZHANDLEDEIGHTY, ZHANDLEDHUNDRED, ZAPPLIEDFROMTEMPLATE from ZBUDGETMONTH order by 2" \
        "select 'template', ZAMOUNTYEN, ZSTARTMONTHKEY from ZBUDGETTEMPLATE" \
        "select 'alert', * from (select ZREQUESTID, ZSTATERAW from ZBUDGETALERTINTENT order by 1)"
    do
        table=$(echo "$query" | sed -E 's/.* from (Z[A-Z]+).*/\1/')
        [ -z "$(sqlite3 "$1" "select 1 from sqlite_master where name = '$table'")" ] || sqlite3 "$1" "$query"
    done
}
dump "$SUPPORT/default.store" > "$OUT/before.txt"

# The update.
xcrun simctl install "$UDID" "$WORK/dd-new/$APP"
xcrun simctl launch "$UDID" "$BUNDLE" >/dev/null; sleep 6
xcrun simctl io "$UDID" screenshot "$OUT/2-new-ledger.png" >/dev/null 2>&1
xcrun simctl terminate "$UDID" "$BUNDLE"

SUPPORT="$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)/Library/Application Support"
STORE="$SUPPORT/default.store"
dump "$STORE" > "$OUT/after.txt"
echo "Upgraded store ($STORE_NAME):"
sed 's/^/  /' "$OUT/after.txt"
echo "  photo files: $(ls "$SUPPORT/Receipts" | wc -l | tr -d ' ')"
CHANGES=$(sqlite3 "$STORE" "select count(*) from ZPAYCYCLECHANGE")
echo "  pay cycle changes: $CHANGES"
echo "Screenshots: $OUT"
diff "$OUT/before.txt" "$OUT/after.txt" || { echo "FAILED: the update changed the data above"; exit 1; }
[ -f "$SUPPORT/Receipts/$PHOTO.jpg" ] || { echo "FAILED: the receipt photo is gone"; exit 1; }
[ "$CHANGES" = 0 ] || { echo "FAILED: not in calendar mode"; exit 1; }
echo "OK: same data as before the update, in calendar mode"
