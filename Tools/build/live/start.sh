#!/usr/bin/env bash
# Keep the title screen available when a tester chooses Quit. Never delete saves.
set -eu
umask 077
exec 9>runtime/play.lock
flock -n 9 || exit 1
echo $$ > runtime/start.pid
while true; do
    time_started=$SECONDS
    bash game.sh >> logs/game.log 2>&1 || true
    if (( SECONDS - time_started < 5 )); then exit 1; fi
done
