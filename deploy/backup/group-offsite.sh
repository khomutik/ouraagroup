#!/usr/bin/env bash
# Copy the already encrypted group restic repositories to a dedicated R2 remote.
set -euo pipefail
umask 077
: "${RCLONE_CONFIG:?Use an administrator-owned config outside Git}"
: "${PN_OFFSITE_REMOTE:?Use a dedicated bucket such as group-offsite:pn-offsite-backup-private}"
root=${PN_BACKUP_ROOT:-/srv/onedash-backups}
repos=(pnsite-backup/repo pnzoom-backup/repo)
limit=$((256 * 1024 * 1024))
exec 9>/run/pn-offsite-backup.lock
flock -n 9
for repo in "${repos[@]}"; do
  test -s "$root/$repo/config"
  test -s "$(find "$root/$repo/snapshots" -maxdepth 1 -type f -print -quit)"
  test -z "$(find "$root/$repo/locks" -maxdepth 1 -type f -print -quit)"
done
work=$(mktemp -d)
trap 'rm -f -- "$work/group.tar.gz"; rmdir -- "$work"' EXIT
(
  cd "$root"
  total=$(du -cb -- "${repos[@]}" | tail -1 | cut -f1)
  test "$total" -le "$limit"
  tar --exclude='*/repo/locks/*' -czf "$work/group.tar.gz" -- "${repos[@]}"
)
test "$(stat -c %s "$work/group.tar.gz")" -le "$limit"
tar -tzf "$work/group.tar.gz" >/dev/null
# Alternate two names. A replacement keeps at least one previous slot.
week=$(date -u +%V)
slot=$((10#$week % 2))
target="$PN_OFFSITE_REMOTE/group/restic-$slot.tar.gz"
rclone copyto --retries 2 --low-level-retries 2 "$work/group.tar.gz" "$target"
expected=$(sha256sum "$work/group.tar.gz" | cut -d' ' -f1)
received=$(rclone cat "$target" | sha256sum | cut -d' ' -f1)
test "$expected" = "$received"
printf '%s\n' 'Independent encrypted group archive verified by download.'
