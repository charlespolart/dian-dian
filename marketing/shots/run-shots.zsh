#!/bin/zsh
# The raw store screenshots of one language on one simulator (Charles, 2026-12-11).
#
#   zsh marketing/shots/run-shots.zsh <simulator id> <en|fr|zhCN|zhTW> <out dir> [flutter test args]
#
# Needs the local backend on :3001 and the store accounts:
#   cd backend && npx tsx scripts/seed-store-accounts.ts ../marketing/out/store-accounts.txt
#   then, per account: npx tsx scripts/seed-stats-local.ts <email> <en|fr|zh-CN|zh-TW> --replace --store
# ACCOUNTS overrides the accounts file (default marketing/out/store-accounts.txt, never committed).
# SCREEN=<display> takes the shots on one screen of a device with two (the
# iPhone Duo; simctl io <simulator> enumerate lists them).
# KEEP=1 keeps the installed app (and the widgets placed on the home screen):
# with --dart-define=SHOT_MODE=widgets --no-uninstall, the run only signs in.
SIM=$1; LANG_=$2; OUT=$3; shift 3
ROOT=${0:A:h:h:h}
ACCOUNTS=${ACCOUNTS:-$ROOT/marketing/out/store-accounts.txt}
read -r _ EMAIL PASS <<< "$(grep "^$LANG_ " $ACCOUNTS)"
[ -z "$PASS" ] && { echo "no $LANG_ account in $ACCOUNTS"; exit 1; }
mkdir -p $OUT
# 9:41, full bars, a full battery not charging.
xcrun simctl status_bar $SIM override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100 >/dev/null 2>&1
[ -z "$KEEP" ] && xcrun simctl uninstall $SIM app.mydiandian >/dev/null 2>&1
xcrun simctl keychain $SIM reset >/dev/null 2>&1
python3 $ROOT/marketing/shots/shot_server.py $SIM $OUT 3999 ${SCREEN:+$SCREEN} > $OUT/server.log 2>&1 &
SERVER=$!
sleep 1
cd $ROOT/flutter_app
flutter test integration_test/store_shots_app_test.dart -d $SIM --dart-define=SHOT_EMAIL=$EMAIL --dart-define=SHOT_PASSWORD=$PASS --dart-define=SHOT_PREFIX=$LANG_ "$@" > $OUT/test.log 2>&1
CODE=$?
kill $SERVER 2>/dev/null
echo "exit=$CODE $(tail -1 $OUT/test.log | cut -c1-150)"
