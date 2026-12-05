#!/usr/bin/env bash
set -euo pipefail
umask 077
project=/srv/nafanya-zoom-sender
volume=$(docker volume inspect --format '{{.Mountpoint}}' nafanya-zoom-sender_zoom-sender-profile)
test "$volume" = /var/lib/docker/volumes/nafanya-zoom-sender_zoom-sender-profile/_data
test -s "$project/.env"
test -d "$volume"
repo=/srv/onedash-backups/pnzoom-backup/repo
password=/etc/onedash/zoom-backup/restic-password
restic=(/usr/bin/restic --no-cache -r "$repo" --password-file "$password")
exec 9>/run/lock/aa-zoom-snapshot.lock
flock -n 9
"${restic[@]}" backup --quiet --host AA_PN --tag pnzoom-aa \
    --exclude '**/.git' --exclude '**/node_modules' --exclude '**/Cache' --exclude '**/Code Cache' --exclude '**/GPUCache' --exclude '**/logs' \
    "$project" "$volume" /etc/caddy/max-proxy.env /etc/caddy/max-russian-trusted-ca.pem
"${restic[@]}" check
"${restic[@]}" forget --quiet --host AA_PN --tag pnzoom-aa --keep-last 3 --prune
