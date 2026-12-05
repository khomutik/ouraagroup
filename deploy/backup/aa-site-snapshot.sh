#!/usr/bin/env bash
set -euo pipefail
umask 077
root=/var/lib/pn-site-snapshots
recipient=/etc/onedash/pn-site-age-recipient
site=/srv/pochtinormalnye-site
test -s "$recipient"
test -f "$site/cms-data/content.json"
exec 9>/run/lock/pn-site-snapshot.lock
flock -n 9
slot=$(date -u +%u)
temp=$(mktemp "$root/.site.XXXXXX")
trap 'rm -f -- "$temp"' EXIT
tar --exclude='pochtinormalnye-site/.git' --exclude='pochtinormalnye-site/.github' -czf - -C /srv pochtinormalnye-site |
  age -R "$recipient" > "$temp"
test -s "$temp"
test "$(stat -c '%s' "$temp")" -lt 100663296
mv -Tf "$temp" "$root/site-$slot.tar.gz.age"
