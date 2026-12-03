#!/usr/bin/env bash
set -euo pipefail
umask 077
profile=$1
cfg=/etc/onedash-backup/$profile
set -a
. "$cfg/restic.env"
set +a
restic_cmd=(restic --no-cache -o "sftp.command=ssh -F $cfg/ssh_config -s backup sftp")
exec 9>"/run/onedash-backup-$profile.lock"
flock -n 9
case "$profile" in
  pnsite)
    paths=(/srv/pochtinormalnye-site /etc/caddy/Caddyfile)
    exclusions=(--exclude '**/.git' --exclude '**/node_modules')
    ;;
  pnzoom)
    volume=$(docker volume inspect --format '{{.Mountpoint}}' nafanya-zoom-sender_zoom-sender-profile)
    paths=(/home/masha/nafanya-zoom-sender "$volume" /etc/caddy/max-proxy.env /etc/caddy/max-russian-trusted-ca.pem)
    exclusions=(--exclude '**/.git' --exclude '**/node_modules' --exclude '**/Cache' --exclude '**/Code Cache' --exclude '**/GPUCache' --exclude '**/logs')
    ;;
  *) exit 2 ;;
esac
"${restic_cmd[@]}" backup --quiet --tag "$profile" "${exclusions[@]}" "${paths[@]}"
"${restic_cmd[@]}" forget --quiet --tag "$profile" --keep-last 3 --prune
"${restic_cmd[@]}" check
