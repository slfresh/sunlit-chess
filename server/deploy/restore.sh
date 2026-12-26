#!/bin/bash
# Goes back to a daily copy of the database: bash restore.sh 2026-01-31. See README.md.
set -euo pipefail
cd /var/lib/private/chess
copy=backup/chess-${1:-}.db
[ -f "$copy" ] || { echo "There is no copy of that day. There are:"; ls backup; exit 1; }
# First, so that a full disk or an interruption changes nothing.
cp -p "$copy" restored.db
systemctl stop chess-server
before=before-$(date +%Y%m%d-%H%M%S)
mkdir -m 700 "$before"
for file in chess.db chess.db-wal chess.db-shm; do [ ! -e $file ] || mv $file "$before/"; done
mv restored.db chess.db
systemctl start chess-server
echo "Went back to $copy. The database from before is in $PWD/$before"
