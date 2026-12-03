#!/usr/bin/env bash
# Read Cloudflare state with existing tightly scoped credentials. Never write to source services.
set -euo pipefail
umask 077
: "${PN_WRANGLER_BIN:?Path to a vetted Wrangler executable}"
: "${CLOUDFLARE_API_TOKEN:?Supply a protected D1 export credential}"
: "${PN_D1_DATABASE:?Source D1 name}"
: "${PN_D1_WRANGLER_CONFIG:?Verified group configuration file}"
: "${RCLONE_CONFIG:?Use a root-only config outside Git}"
: "${PN_LIBRARY_REMOTE:?Use a read-only source-bucket credential}"
: "${PN_OFFSITE_REMOTE:?Use a credential restricted to the backup bucket}"
: "${PN_GROUP_AGE_RECIPIENT:?Public age recipient for group backup}"
exec 9>/run/pn-cloudflare-backup.lock
flock -n 9
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
week=$(date -u +%V)
slot=$((10#$week % 2))
limit=$((256 * 1024 * 1024))
upload() {
  local archive=$1 target=$2 expected received
  test "$(stat -c %s "$archive")" -le "$limit"
  rclone copyto --retries 2 --low-level-retries 2 "$archive" "$target"
  expected=$(sha256sum "$archive" | cut -d' ' -f1)
  received=$(rclone cat "$target" | sha256sum | cut -d' ' -f1)
  test "$expected" = "$received"
}

# Wrangler prints an ephemeral signed export URL. Keep command output out of logs.
if ! "$PN_WRANGLER_BIN" -c "$PN_D1_WRANGLER_CONFIG" d1 export "$PN_D1_DATABASE" --remote \
    --skip-confirmation --output "$work/d1.sql" >/dev/null 2>&1; then
  echo 'D1 export failed' >&2
  exit 1
fi
stat -c %s "$work/d1.sql" | awk -v limit="$limit" '$1>0 && $1<=limit {ok=1} END{exit !ok}'
python3 - "$work/d1.sql" <<'PY'
from pathlib import Path
import sqlite3
import sys
with sqlite3.connect(':memory:') as db:
    db.set_authorizer(lambda action, *_: sqlite3.SQLITE_DENY
                      if action == sqlite3.SQLITE_ATTACH else sqlite3.SQLITE_OK)
    db.executescript(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
    assert db.execute('pragma integrity_check').fetchone()==('ok',)
    assert db.execute("select count(*) from sqlite_master where type='table'").fetchone()[0]>0
PY
age -r "$PN_GROUP_AGE_RECIPIENT" -o "$work/d1.sql.age" "$work/d1.sql"
rm -f -- "$work/d1.sql"
upload "$work/d1.sql.age" "$PN_OFFSITE_REMOTE/cloudflare/support-chat-$slot.sql.age"

rclone size --json "$PN_LIBRARY_REMOTE" | python3 -c \
  'import json,sys; p=json.load(sys.stdin); assert 0<p["count"]<=500 and 0<p["bytes"]<=192*1024*1024'
rclone copy "$PN_LIBRARY_REMOTE" "$work/library" --checkers 2 --transfers 2 --max-size 192Mi
rclone check "$PN_LIBRARY_REMOTE" "$work/library" --download --checkers 2
(cd "$work"; find library -type f -print0 | sort -z | xargs -0 sha256sum > files.sha256)
tar -cf - -C "$work" library files.sha256 | age -r "$PN_GROUP_AGE_RECIPIENT" -o "$work/r2-library.tar.age"
upload "$work/r2-library.tar.age" "$PN_OFFSITE_REMOTE/cloudflare/zoom-library-$slot.tar.age"
echo 'D1 and library archives verified by download.'
