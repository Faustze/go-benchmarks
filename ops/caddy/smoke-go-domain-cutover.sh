#!/usr/bin/env bash
set -Eeuo pipefail

hosts=(go.faustze.tech go.faustze.ru)
paths=(
  /
  /001-gc-pointers/
  /en/001-gc-pointers/
  '/001-gc-pointers/?probe=a%2Fb&x=1'
  /__cutover-smoke-route-must-404-7__/
)

for host in "${hosts[@]}"; do
  for scheme in http https; do
    for path in "${paths[@]}"; do
      requested="$scheme://$host$path"
      expected_location="https://go.suvorovartem.ru$path"
      expected_status=200
      [[ "$path" == /__cutover-smoke-route-must-404-7__/ ]] && expected_status=404

      headers=$(mktemp)
      first_status=$(curl --path-as-is -sS -o /dev/null -D "$headers" \
        --max-redirs 0 -w '%{http_code}' "$requested")
      location=$(awk 'tolower($1) == "location:" { sub(/\r$/, "", $2); print $2 }' "$headers")
      rm -f "$headers"
      [[ "$first_status" == 301 ]] || { echo "$requested: expected first status 301, got $first_status" >&2; exit 1; }
      [[ "$location" == "$expected_location" ]] || { echo "$requested: unexpected Location: $location" >&2; exit 1; }

      final=$(curl --path-as-is -sS -L --max-redirs 2 -o /dev/null \
        -w $'%{num_redirects}\t%{http_code}\t%{url_effective}' "$requested")
      IFS=$'\t' read -r redirects status effective <<<"$final"
      [[ "$redirects" == 1 ]] || { echo "$requested: expected exactly one redirect, got $redirects" >&2; exit 1; }
      [[ "$status" == "$expected_status" ]] || { echo "$requested: expected final $expected_status, got $status" >&2; exit 1; }
      [[ "$effective" == "$expected_location" ]] || { echo "$requested: final URL mismatch: $effective" >&2; exit 1; }
      printf 'PASS %s -> %s -> %s (%s)\n' "$requested" "$location" "$effective" "$status"
    done
  done
done

for host in "${hosts[@]}" go.suvorovartem.ru; do
  tls=$(timeout 15 openssl s_client -connect "$host:443" -servername "$host" \
    -verify_hostname "$host" -verify_return_error -brief </dev/null 2>&1 || true)
  grep -Fq 'Verification: OK' <<<"$tls" || { echo "$host: TLS chain/hostname validation failed" >&2; printf '%s\n' "$tls" >&2; exit 1; }
  echo "PASS TLS hostname and chain: $host"
done

for host in suvorovartem.ru www.suvorovartem.ru; do
  result=$(curl -sS -L --max-redirs 3 -o /dev/null -w $'%{http_code}\t%{num_redirects}\t%{url_effective}' "https://$host/")
  IFS=$'\t' read -r status redirects effective <<<"$result"
  [[ "$status" == 200 ]] || { echo "Portfolio $host unavailable: $result" >&2; exit 1; }
  printf 'PASS existing portfolio %s (%s redirects, %s)\n' "$host" "$redirects" "$effective"
done

echo 'Browser check required: open redirected URLs ending in #g-gogc and #g-metrics and confirm each anchor lands on the matching glossary heading.'
