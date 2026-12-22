#!/usr/bin/env bash
set -Eeuo pipefail

cd /home/ubuntu/faustze-tech
file=sites/go-domain-redirects.caddy
candidate=/home/ubuntu/go-domain-redirects.caddy.candidate
stamp=$(date -u +%Y%m%dT%H%M%SZ)

compose() {
  docker compose -f compose.yaml \
    -f /home/ubuntu/archives/caddy-preupgrade-20261220-103447/caddy-upgrade.yaml \
    "$@"
}

had_previous=0
if [[ -e "$file" ]]; then
  backup="$file.bak.$stamp"
  cp -a "$file" "$backup"
  had_previous=1
else
  backup=""
fi

restore_on_error() {
  local rc=$?
  trap - ERR
  echo "Apply failed (status $rc); restoring previous route file" >&2
  if (( had_previous )); then
    cp -a "$backup" "$file" || echo "Could not restore $backup; operator action required" >&2
  else
    rm -f "$file" || echo "Could not remove $file; operator action required" >&2
  fi
  if compose exec -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile \
    && compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile; then
    echo "Previous Caddy config restored and reloaded" >&2
  else
    echo "Automatic rollback validation/reload failed; operator action required" >&2
  fi
  exit "$rc"
}
trap restore_on_error ERR

install -o ubuntu -g ubuntu -m 0644 "$candidate" "$file"
compose exec -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile

trap - ERR
if (( had_previous )); then
  echo "Caddy route applied; backup retained at $backup"
else
  echo "Caddy route applied; previous state was absent"
fi
