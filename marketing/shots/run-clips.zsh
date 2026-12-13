#!/bin/zsh
# The raw recording of one promo scene on one simulator (Charles, 2026-12-13).
#
#   zsh marketing/shots/run-clips.zsh <simulator id> <en|fr|zhCN|zhTW> <out dir> <clip> [flutter test args]
#
# Writes <out dir>/<lang>-<clip>.mov (the simulator's screen, no sound) and
# <lang>-<clip>.json (the gestures: instant, place, the app's sound), which
# marketing/video renders. <clip> is a scene of
# flutter_app/integration_test/promo_clips_app_test.dart.
#
# Needs the local backend on :3001 and the promo accounts (free, three
# trackers, the week the video fills left empty):
#   cd backend && npx tsx scripts/seed-store-accounts.ts ../marketing/out/promo-accounts.txt promo
#   then: npx tsx scripts/seed-stats-local.ts promo-en@example.com en --replace --free \
#           --only=mood,sleep,reading --empty-from=<Monday of the week to fill>
# ACCOUNTS overrides the accounts file (default marketing/out/promo-accounts.txt, never committed).
SIM=$1; LANG_=$2; OUT=$3; CLIP=$4; shift 4
ROOT=${0:A:h:h:h}
ACCOUNTS=${ACCOUNTS:-$ROOT/marketing/out/promo-accounts.txt}
read -r _ EMAIL PASS <<< "$(grep "^$LANG_ " $ACCOUNTS)"
[ -z "$PASS" ] && { echo "no $LANG_ account in $ACCOUNTS"; exit 1; }
mkdir -p $OUT
# 9:41, full bars, a full battery not charging.
xcrun simctl status_bar $SIM override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100 >/dev/null 2>&1
xcrun simctl uninstall $SIM app.mydiandian >/dev/null 2>&1
xcrun simctl keychain $SIM reset >/dev/null 2>&1
python3 $ROOT/marketing/shots/shot_server.py $SIM $OUT 3999 > $OUT/server.log 2>&1 &
SERVER=$!
sleep 1
cd $ROOT/flutter_app
flutter test integration_test/promo_clips_app_test.dart -d $SIM --dart-define=SHOT_EMAIL=$EMAIL --dart-define=SHOT_PASSWORD=$PASS --dart-define=SHOT_PREFIX=$LANG_ --dart-define=CLIP=$CLIP "$@" > $OUT/test.log 2>&1
CODE=$?
# TERM, not KILL: the server ends a recording still running, so its file is whole.
kill -TERM $SERVER 2>/dev/null
wait $SERVER 2>/dev/null
echo "exit=$CODE $(tail -1 $OUT/test.log | cut -c1-150)"
