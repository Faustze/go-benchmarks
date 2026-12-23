# M1.2 — Domain cutover preflight and runbook

**Observed:** 2026-12-22 14:42 UTC

**Scope:** read-only checks and prepared artifacts only. No DNS, GitHub Pages, Caddy, firewall, TLS, or production changes were made by this session. The owner separately confirmed applying DNS records and changing the Pages custom domain before this refresh.

## Current status and InvalidDNSError diagnosis

GitHub Pages API reports custom domain `go.suvorovartem.ru`, source `main`, `status=built`, but `https_enforced=false` and no approved certificate details. `web/static/CNAME` on `main` is `go.suvorovartem.ru` (PR #8 is merged). The owner sees `InvalidDNSError` in Pages settings.

The **new hostname's record is correct and visible**: all four authoritative SpaceWeb servers return `go.suvorovartem.ru CNAME faustze.github.io.` with TTL 600; Cloudflare `1.1.1.1` and Google `8.8.8.8` return the same CNAME. HTTP currently returns `200` from GitHub Pages. HTTPS does not validate: the server presents a wildcard `*.github.io` certificate, not a certificate for `go.suvorovartem.ru`. Pages has not finished custom-domain TLS issuance/enforcement.

This evidence does not support a typo or incomplete propagation of the **new target CNAME**. If the DNS change was recent, a GitHub-side cached prior NXDOMAIN or Pages validation/certificate delay is still possible. Allow at least the negative-cache TTL (600 seconds from the last DNS change), refresh/recheck Pages, and use GitHub Support if the error persists while authoritative and both recursive resolvers continue to agree. The Pages API does not return the UI's detailed `InvalidDNSError` reason, so the exact GitHub-side cause is **not confirmed**.

Separately, legacy DNS is inconsistent and needs SpaceWeb attention before declaring redirect DNS stable:

| Name | `ns1`, `ns3`, `ns4` authoritative | `ns2` authoritative | Cloudflare | Google |
| --- | --- | --- | --- | --- |
| `go.suvorovartem.ru` | CNAME `faustze.github.io.` | same | same | same |
| `go.faustze.tech` | A `77.91.74.182`, no CNAME | stale CNAME `faustze.github.io.` | A `77.91.74.182` | stale CNAME observed in A answer/cache |
| `go.faustze.ru` | A `77.91.74.182` | NXDOMAIN | NXDOMAIN | A `77.91.74.182` |

The SOA serial shown was `2026121603` across SpaceWeb responses even though `ns2` returns older legacy records. This is an authoritative answer inconsistency, not merely a recursive cache. Ask SpaceWeb to synchronize/repair `ns2`; do not change the already-correct new target CNAME. Public resolvers are also still split for legacy names.

After the owner's DNS edits, both old names resolve to RU-VMNANO from some resolvers. Read-only HTTP probes currently show `308` from Caddy to HTTPS on the **same old hostname**; HTTPS fails with a TLS internal error. The intended Caddy redirect has not been deployed, as instructed. Therefore the two old domains are currently not usable over HTTPS and the desired 301 is not active.

## Read-only infrastructure findings

- All three apex zones are delegated to SpaceWeb. The owner confirmed account access to all three. The zone records themselves are owner-applied; this session made no edits.
- RU-VMNANO public IPv4 is `77.91.74.182`; external TCP 80 and 443 probes succeeded. No public IPv6 address/AAAA was found.
- RU-VMNANO Caddy and portfolio containers are running. Caddy mounts `/home/ubuntu/faustze-tech/Caddyfile` and `/home/ubuntu/faustze-tech/sites` read-only at `/etc/caddy/`. The top-level file imports `sites/*.caddy`.
- The host directory is not a Git worktree; no GitHub source repository or established update runbook was found. The running container labels name both `compose.yaml` and `/home/ubuntu/archives/caddy-preupgrade-20261220-103447/caddy-upgrade.yaml`. Those exact files passed read-only `docker compose ... config --quiet`; current Caddy config passed `caddy validate`.
- `caddy list-modules` showed ACME but no `dns.providers.*`; DNS-01 pre-issuance through SpaceWeb is not available in the currently running binary based on that check.
- Existing portfolio is served by the same RU-VMNANO Caddy. It must be checked during the final smoke; no portfolio config was changed.

## Prepared Caddy redirect and recovery

[`ops/caddy/go-domain-redirects.caddy`](../ops/caddy/go-domain-redirects.caddy) contains explicit HTTP and HTTPS site blocks for both old hosts. Read-only `caddy adapt` showed one `:80` and one `:443` server, both matching the old hostnames and returning one direct 301 with `Location: https://go.suvorovartem.ru{http.request.uri}`. No config was installed or reloaded.

[`ops/caddy/apply-go-domain-redirects.sh`](../ops/caddy/apply-go-domain-redirects.sh) stages the route, validates the full Caddyfile, and gracefully reloads the existing container. An `ERR` trap automatically restores the prior file (or removes the new one if it was previously absent), then validates/reloads the restored config if install, validation, or reload fails. If automatic recovery validation/reload also fails, it prints an operator-action error. The script was not run.

For a future authorized operation, from this repository root:

```sh
scp ops/caddy/go-domain-redirects.caddy ops/caddy/apply-go-domain-redirects.sh \
  ru-vmnano:/home/ubuntu/
ssh ru-vmnano 'bash /home/ubuntu/apply-go-domain-redirects.sh'
```

The script uses the Compose file pair recorded in the Caddy container labels and calls `caddy validate` then `caddy reload`. It never calls `docker compose up`, restart, or recreate. Review the script and confirm the dated overlay still represents the intended active deployment before execution.

Manual rollback remains available if the script itself cannot recover: restore the timestamped `sites/go-domain-redirects.caddy.bak.*` file printed by the script, or remove `sites/go-domain-redirects.caddy` if it was previously absent; run the same Compose `caddy validate` and `caddy reload` commands. Keep the backup until smoke passes.

## DNS records currently intended

The owner applied these SpaceWeb records at TTL 600 seconds:

| Zone owner | Type | Value | Current observation |
| --- | --- | --- | --- |
| `go` in `suvorovartem.ru` | CNAME | `faustze.github.io.` | Correct and consistent across all four authoritative servers and both public resolvers |
| `go` in `faustze.tech` | A | `77.91.74.182` | Correct on three authoritative servers; `ns2` still answers old CNAME |
| `go` in `faustze.ru` | A | `77.91.74.182` | Correct on three authoritative servers; `ns2` still answers NXDOMAIN |

No AAAA is intended because RU-VMNANO has no public IPv6. Do not add or change records until SpaceWeb resolves the `ns2` inconsistency. No separate rollback for `go.faustze.ru` is required per owner direction.

## One unified cutover sequence

1. **Hold.** Current target HTTPS fails hostname verification and legacy HTTPS fails. Do not announce cutover complete. Keep Issue #7 open.
2. **Repair/confirm DNS.** Ask SpaceWeb to synchronize `ns2`. Recheck the exact records above on all four authoritative NS and on `1.1.1.1` and `8.8.8.8`; all must agree. Recheck after the 600-second TTL/cache window.
3. **Wait for Pages.** Keep `go.suvorovartem.ru CNAME faustze.github.io.` and the merged site CNAME. Refresh Pages custom-domain validation. Proceed only when Pages reports the new domain valid, HTTPS enforcement is enabled, and `curl` plus `openssl` validate a certificate whose SAN covers `go.suvorovartem.ru`.
4. **Prepare Caddy.** Review the committed route snippet and recovery script; confirm the active Compose overlay and rollback operator. Stage/apply the Caddy route using the script above only after the target HTTPS check passes. Confirm script output, Caddy logs, and no container recreation.
5. **Verify both old hosts.** Run [`ops/caddy/smoke-go-domain-cutover.sh`](../ops/caddy/smoke-go-domain-cutover.sh) from an external host. It tests HTTP and HTTPS for home, RU article, EN article, encoded query, and a missing path; checks exact first `Location`, one redirect, final 200/404, TLS hostname/chain, and both existing portfolio hostnames. Manually verify browser fragments `#g-gogc` and `#g-metrics`.
6. **Accept.** Keep both legacy DNS A records at RU-VMNANO, retain the Caddy backup, and leave Issue #7 open until owner acceptance of successful live HTTPS/301 smoke on both old hosts.

The old `.tech` custom domain and new Pages custom domain cannot be simultaneously configured on this Pages site. A short outage is possible between Pages custom-domain change and healthy target TLS, plus DNS cache convergence. The records are already pointed at RU-VMNANO, so the old host HTTPS outage is currently observable. Do not move them again while Pages validation/SpaceWeb consistency is unresolved.

### TLS stop / rollback criterion

- Before applying Caddy, require target Pages HTTPS to pass hostname and chain validation on **two checks five minutes apart**. If it is not valid within **30 minutes after all authoritative and public DNS answers agree**, stop the cutover; do not try Caddy or claim success. Keep Issue #7 open and escalate to GitHub Support with DNS evidence.
- After Caddy reload, allow **15 minutes** for ACME issuance once both old host A records are consistent on all resolvers. If either legacy HTTPS certificate is still invalid at 15 minutes, or any portfolio smoke fails, stop and restore the prior Caddy file via the recovery script/manual rollback. Do not keep retrying indefinitely.
- Since Pages is already set to the new domain and old DNS was already changed by the owner, a DNS/Pages rollback needs a deliberate owner decision. If restoring the prior `.tech` service, set Pages custom domain back to `go.faustze.tech` and restore its prior CNAME `faustze.github.io.` together; no separate `.ru` rollback is required. Preserve the agreed state for `go.faustze.ru`.

## Live smoke coverage

The committed smoke script checks for each old hostname and both schemes:

- `/`, `/001-gc-pointers/`, `/en/001-gc-pointers/`, and `/001-gc-pointers/?probe=a%2Fb&x=1` must first return 301 with exact `Location: https://go.suvorovartem.ru` plus the same raw path/query, then finish with exactly one redirect and HTTP 200.
- `/__cutover-smoke-route-must-404-7__/` must preserve the same exact one-hop 301 and finish with HTTP 404.
- `openssl s_client -verify_hostname` must validate each old hostname and the new target; curl's default verification also validates TLS during requests.
- `https://suvorovartem.ru/` and `https://www.suvorovartem.ru/` must remain available with final HTTP 200.
- Browser-only fragment checks: `#g-gogc` and `#g-metrics` must land on their matching glossary headings.

The script is for post-cutover use only and has not been run against the current failing setup. It is syntax-checked locally as part of this PR's CI context.

## Live preflight refresh — 2026-12-23 06:10 UTC

This refresh was read-only. The starting worktree was clean; local `main` was synced to merged PR #9 commit `49848eaa9ea89f1db6689c7550a68bf8f82ee4c3` before recording these results. No DNS, Pages, Caddy, TLS, firewall, or production setting was changed.

### DNS observations

Direct queries for A, AAAA, and CNAME were made to all four listed SpaceWeb authoritative servers and to Cloudflare `1.1.1.1` and Google `8.8.8.8`:

| Host | `ns1` | `ns2` | `ns3` | `ns4` | Cloudflare | Google |
| --- | --- | --- | --- | --- | --- | --- |
| `go.suvorovartem.ru` | CNAME `faustze.github.io.` TTL 600 | same | same | **timeout** | same | same |
| `go.faustze.tech` | A `77.91.74.182` TTL 600 | same | same | **timeout** | same | same |
| `go.faustze.ru` | A `77.91.74.182` TTL 600 | same | same | **timeout** | same | same |

The two old hostnames had no AAAA or CNAME answer on the responding servers/resolvers. `ns4.spaceweb.ru` resolved to `89.111.166.50`, but queries to both the hostname and address timed out over UDP and TCP. Therefore, the three DNS records have converged on `ns1`–`ns3` and both public resolvers, but the runbook's requirement that **all four authoritative servers** agree cannot be confirmed. This is the current cutover blocker; ask SpaceWeb to restore/confirm `ns4` authoritative DNS service, then repeat the full record check. Do not infer an answer for `ns4` from the other servers.

### HTTPS and old-host state

- `curl https://go.suvorovartem.ru/` returned HTTP 200 with `ssl_verify_result=0`; `openssl s_client -verify_hostname go.suvorovartem.ru -verify_return_error` returned `Verify return code: 0 (ok)`. This is one passing target HTTPS check. The runbook still requires another passing check five minutes later and all DNS checks to agree.
- HTTP on both old hostnames currently returns `308` to the same hostname's HTTPS URL. Direct HTTPS curl attempts for both returned TLS `internal error` and no HTTP response. Separate direct `openssl s_client` probes for both returned `Verify return code: 0 (ok)`, so the TLS observations are inconsistent across clients; old-host HTTPS must be rechecked during the eventual smoke. The requested direct 301 is not active.
- The portfolio apex returned HTTPS 200. `www.suvorovartem.ru` returned a verified HTTPS 301 to the apex; the post-cutover smoke must follow it and confirm final 200.

### Stop decision

The cutover preflight did **not** pass because `ns4` is unreachable. Caddy was not deployed or reloaded, and `ops/caddy/smoke-go-domain-cutover.sh` was not run because it is the post-cutover smoke. Issue #7 remains open. Resume only after `ns4` responds authoritatively with the same records, the DNS answers remain consistent after TTL/cache convergence, and the new-domain HTTPS check passes twice at least five minutes apart. Then follow the existing unified cutover sequence and its TLS stop/rollback timers above.

## Multi-network follow-up — 2026-12-23 06:22 UTC

### Direct DNS reachability

The ns4 tests used its literal IPv4 `89.111.166.50` with `dig -4 @89.111.166.50`; they did not use the host's DNS resolver or HTTP proxy. From each machine, `ip route get 89.111.166.50` selected its ordinary physical interface/default gateway (`enp5s0` on HOME, `enp3s0` on RU-VMNANO, `enp1s0` on VPSN), not a VPN interface. SSH access to the hosts uses the tailnet, but the DNS route reported on each remote host is independent of that SSH path.

| Source | Direct UDP/53 to ns4 | Direct TCP/53 to ns4 | Control observations |
| --- | --- | --- | --- |
| HOME | Timed out for all three names | Timed out for all three names | Direct query to ns1 and recursive Cloudflare/Google queries succeeded |
| RU-VMNANO | Timed out for all three names | Timed out for all three names | Direct queries to ns1–ns3 and recursive Cloudflare/Google queries succeeded |
| VPSN | Timed out for all three names | Timed out for all three names | Recursive Cloudflare/Google queries succeeded; direct queries to ns1 also timed out |

The tested names were `go.suvorovartem.ru CNAME`, `go.faustze.tech A`, and `go.faustze.ru A`. A, AAAA, and CNAME checks through ns1–ns3 and recursive Cloudflare/Google resolvers agree: target CNAME `faustze.github.io.` TTL 600; both legacy A records `77.91.74.182` TTL 600; no AAAA or legacy CNAME answers. Thus DNS record values are consistent wherever authoritative/recursive answers are available. ns4 remains unverified. Since VPSN cannot reach ns1 either while its recursive resolver queries work, that vantage also has a path/filtering issue to SpaceWeb authoritative DNS; HOME and RU-VMNANO can reach ns1–ns3 but not ns4.

### Second target HTTPS check

At 06:20:22 UTC, more than five minutes after the first successful check (06:10 UTC), `curl --noproxy '*' --resolve go.suvorovartem.ru:443:185.199.108.153 https://go.suvorovartem.ru/` returned HTTP 200 with TLS verify result 0. `openssl s_client` against the pinned GitHub Pages IPv4 with SNI and hostname verification reported subject `CN=go.suvorovartem.ru`, Let's Encrypt issuer, and `Verify return code: 0 (ok)`. This satisfies the two-check target HTTPS timing requirement. It does not override the unresolved ns4 authoritative check, so the cutover remains stopped.

### Draft request for SpaceWeb support

Prepared for the owner to submit; it has not been sent:

> **Subject:** Please check authoritative DNS availability for ns4.spaceweb.ru
>
> Hello. Please check why `ns4.spaceweb.ru` (`89.111.166.50`) is not responding as an authoritative DNS server for our zones. On 2026-12-23 around 06:20 UTC, direct `dig -4` queries to the IP timed out over both UDP/53 and TCP/53 from HOME, RU-VMNANO, and VPSN. Each source used a direct route through its normal network interface, a literal resolver IP, and no HTTP proxy or local recursive resolver. Queries covered `go.suvorovartem.ru CNAME`, `go.faustze.tech A`, and `go.faustze.ru A`.
>
> As controls, HOME and RU-VMNANO can query SpaceWeb ns1–ns3 directly, and all three sources can query Cloudflare `1.1.1.1` and Google `8.8.8.8`. VPSN cannot query ns1 either, which may indicate a source-specific path/filter; however, ns4 also times out from HOME and RU-VMNANO where ns1–ns3 respond. The responding authorities and both public resolvers agree on: `go.suvorovartem.ru CNAME faustze.github.io.` TTL 600; `go.faustze.tech A 77.91.74.182` TTL 600; `go.faustze.ru A 77.91.74.182` TTL 600; no AAAA records for these hosts.
>
> Please confirm that ns4 is expected to serve these zones, check its UDP/TCP port 53 listener and any network ACL/rate-limit affecting external queries, and synchronize its zone data with ns1–ns3. We will repeat direct authoritative queries after your update. We have not changed DNS during this investigation.

No Caddy change or post-cutover smoke was performed: the runbook requires agreement from every authoritative server. Keep PR #10 as Draft and Issue #7 open until ns4 answers consistently, the Caddy cutover succeeds, and the complete live smoke passes.
