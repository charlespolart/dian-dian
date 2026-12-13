#!/bin/zsh
# The raw recording of one promo scene on one simulator (Charles, 2026-12-13).
#
#   zsh marketing/shots/run-clips.zsh <simulator id> <en|fr> <out dir> <clip> [flutter test args]
#
# Writes <out dir>/<lang>-<clip>.mov (the simulator's screen, no sound) and
# <lang>-<clip>.json (the gestures: instant, place, the app's sound), which
# marketing/video renders. <clip> is a scene of
# flutter_app/integration_test/promo_clips_app_test.dart.
#
# The scene plays into a folder of its own; its files replace the former
# ones only when it ends well (exit 0). A scene that fails leaves them as
# they were, and what it recorded under <out dir>/failed/ to look at. The
# exit code is the test's.
#
# REHEARSAL=1 plays the scene to test it, on any day (`note` and `stills`
# are framed for a Sunday and refuse the others): everything goes to
# <out dir>/rehearsal/, never among the recordings the videos are made of.
#
# Needs the local backend on :3001 and the promo accounts, each seeded for
# its scene (marketing/video/README.md has the table):
#   (cd backend && npx tsx scripts/seed-store-accounts.ts ../marketing/out/promo-accounts.txt promo)
#   (cd backend && npx tsx scripts/seed-stats-local.ts promo-en@example.com en --replace --free --only=mood,sleep,reading)
# ACCOUNTS overrides the accounts file (default marketing/out/promo-accounts.txt, never committed).
[ $# -lt 4 ] && { echo "usage: zsh run-clips.zsh <simulator id> <en|fr> <out dir> <clip> [flutter test args]"; exit 2; }
SIM=$1; LANG_=$2; OUT=$3; CLIP=$4; shift 4
ROOT=${0:A:h:h:h}
PORT=3999
ACCOUNTS=${ACCOUNTS:-$ROOT/marketing/out/promo-accounts.txt}
[[ $LANG_ == (en|fr) ]] || { echo "the videos have their words in en and fr, not « $LANG_ »"; exit 2; }
read -r _ EMAIL PASS <<< "$(grep "^$LANG_ " $ACCOUNTS)"
[ -z "$PASS" ] && { echo "no $LANG_ account in $ACCOUNTS"; exit 1; }
EXTRA=()
[ -n "$REHEARSAL" ] && { OUT=$OUT/rehearsal; EXTRA=(--dart-define=SHOT_REHEARSAL=true); }
mkdir -p $OUT
# A server left from another run would take this one's requests and write into its own folder.
nc -z 127.0.0.1 $PORT 2>/dev/null && { echo "port $PORT is taken (a capture server left running?): stop it first"; exit 1; }
RUN=$OUT/.run-$$
rm -rf $RUN && mkdir -p $RUN
# 9:41, full bars, a full battery not charging.
xcrun simctl status_bar $SIM override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100 >/dev/null 2>&1
xcrun simctl uninstall $SIM app.mydiandian >/dev/null 2>&1
xcrun simctl keychain $SIM reset >/dev/null 2>&1
python3 $ROOT/marketing/shots/shot_server.py $SIM $RUN $PORT > $OUT/server.log 2>&1 &
SERVER=$!
sleep 1
kill -0 $SERVER 2>/dev/null || { echo "the capture server did not start: see $OUT/server.log"; rm -rf $RUN; exit 1; }
cd $ROOT/flutter_app
flutter test integration_test/promo_clips_app_test.dart -d $SIM --dart-define=SHOT_EMAIL=$EMAIL --dart-define=SHOT_PASSWORD=$PASS --dart-define=SHOT_PREFIX=$LANG_ --dart-define=SHOT_PORT=$PORT --dart-define=CLIP=$CLIP $EXTRA "$@" > $OUT/test.log 2>&1
CODE=$?
# TERM, not KILL: the server ends a recording still running, so its file is whole.
kill -TERM $SERVER 2>/dev/null
wait $SERVER 2>/dev/null
xcrun simctl status_bar $SIM clear >/dev/null 2>&1
MADE=($RUN/*(N))
if [ $CODE -eq 0 ]; then
  (( $#MADE )) && mv -f $MADE $OUT/
else
  rm -rf $OUT/failed
  (( $#MADE )) && mkdir -p $OUT/failed && mv -f $MADE $OUT/failed/
fi
rm -rf $RUN
echo "exit=$CODE $(tail -1 $OUT/test.log | cut -c1-150)"
exit $CODE
