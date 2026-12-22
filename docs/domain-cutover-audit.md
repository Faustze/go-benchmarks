# M1.2 Discovery — Live Domain Cutover

**Repository:** `Faustze/go-benchmarks`  
**Observed:** 2026-12-22 14:07 UTC  
**Scope:** read-only discovery. No DNS, GitHub Pages, server, firewall, Nginx, TLS, or production settings were changed.

## Executive result

The site is still live on GitHub Pages at `go.faustze.tech`. The target `go.suvorovartem.ru` and second legacy hostname `go.faustze.ru` both return authoritative `NXDOMAIN`, so they have no current DNS endpoints, TLS certificates, or externally testable HTTP behavior. GitHub Pages is configured for the old `.tech` hostname, with HTTPS enforced and an approved certificate.

An existing redirect-capable endpoint is available without creating a server: `RU-VMNANO` runs Caddy with public listeners on ports 80 and 443. Its mounted configuration already has apex `faustze.ru` redirects and currently redirects them to `https://suvorovartem.ru{uri}`. It has no `go.faustze.tech`, `go.faustze.ru`, or `go.suvorovartem.ru` site block today. Adding the two legacy `go.` hostnames is a future production change and requires DNS plus Caddy configuration/TLS work. No change was made during this audit.

`VPSN` is not a suitable public redirect endpoint based on this inspection: Nginx/Caddy/Apache were inactive, and the only observed 443 listener was bound to its Tailscale interface. `RU-VMNANO` is the viable existing endpoint, subject to confirming its public firewall/routing and Caddy ACME readiness during an approved implementation phase.

## DNS, TLS, and HTTP observations

DNS values are recursive answers observed during the audit. `go.faustze.tech` CNAME had 572 seconds remaining in cache (the prior response was 599/600 seconds); GitHub Pages target A records also showed 572 seconds. Target AAAA records showed 3572 seconds. The two NXDOMAIN responses had SOA negative TTL 600 seconds. There are no A/AAAA/CNAME RRsets for either NXDOMAIN name.

| Host | DNS A / AAAA / CNAME | DNS TTL observed | HTTPS / TLS | HTTP |
| --- | --- | --- | --- | --- |
| `go.suvorovartem.ru` | NXDOMAIN; no A, AAAA, or CNAME | Negative SOA TTL 600s | No TLS endpoint/certificate can be reached because DNS does not resolve | Not testable at origin; proxy returned 502 in one curl attempt |
| `go.faustze.tech` | CNAME `faustze.github.io.`; target A `185.199.108.153`, `.109.153`, `.110.153`, `.111.153`; target AAAA `2606:50c0:8000::153` through `::8003::153` | CNAME/A 572s remaining; AAAA target 3572s remaining (target RRset TTL 3600s) | `HTTP/2 200`, GitHub.com; certificate subject `CN=go.faustze.tech`, issuer Let's Encrypt `YR2`, valid 2026-11-28 12:12:48 UTC to 2027-02-26 12:12:47 UTC, SAN `go.faustze.tech`. Full chain verified successfully (`Verification: OK`, return code 0). GitHub API reports certificate approved through 2027-02-26. | `301` to `https://go.faustze.tech/`; article request preserved `/001-gc-pointers/?probe=a%2Fb&x=1` exactly while upgrading scheme |
| `go.faustze.ru` | NXDOMAIN; no A, AAAA, or CNAME | Negative SOA TTL 600s | No TLS endpoint/certificate can be reached because DNS does not resolve | Not testable at origin; proxy returned 502 in one curl attempt |

The 502 responses for unresolved names came from the local HTTP proxy, not an origin server. They are not evidence of an origin HTTP response. `openssl s_client` could validate only the resolvable `.tech` endpoint; it could not resolve the two NXDOMAIN names.

## GitHub Pages and deployment

Read-only GitHub API results at audit time:

- Pages status: `built`; custom domain: `go.faustze.tech`; source: workflow deployment from `main`; public site.
- HTTPS enforcement: enabled.
- Protected domain state: verified.
- Pages certificate: approved, domain list contains only `go.faustze.tech`, expiry `2027-02-26`.
- Latest `pages.yml` run: success for `main` SHA `9d570be945600cd49e5dc24e11da3062e765b290`, completed at 2026-12-22 14:05 UTC. The workflow deploy job is part of the run; the API deployment-status endpoint queried with a deployment ID returned 404, so that separate endpoint is not used as evidence.
- Issue #7 was observed open. No action in this discovery closes it.

The target hostname has not been configured in Pages and has no DNS. Pages will need its custom-domain setting changed and a new managed certificate provisioned after DNS points to Pages. Existing `.tech` Pages configuration does not supply redirects for the legacy host.

## Existing redirect infrastructure

Read-only SSH checks found:

- `VPSN` (`ubuntu-vm`): Nginx, Caddy, and Apache inactive; listeners observed on the Tailscale address/interface, not a public `0.0.0.0:80/443` pair.
- `RU-VMNANO` (`120620`): Docker container `faustze-tech-caddy-1` publishes `0.0.0.0:80/443` and IPv6 `:80/443`. The Caddyfile imports `/home/ubuntu/faustze-tech/sites/*.caddy` from a read-only bind mount.
- Existing `sites/portfolio.caddy` handles `suvorovartem.ru`, `www.suvorovartem.ru`, `faustze.ru`, and `www.faustze.ru`. Apex legacy names redirect to `https://suvorovartem.ru{uri}` with 301. This demonstrates an existing host-level Caddy redirect pattern and running endpoint.
- No loaded site block was found for any of the three `go.` names. Existing apex `faustze.ru` routing does not cover `go.faustze.ru` automatically.

The Caddy `{uri}` placeholder preserves the request URI, including the encoded path and query string. The current apex rule is configuration evidence, not a live smoke test for the `go.` names. DNS ownership, public reachability/firewall, ACME challenge success, and certificate issuance for the new `go.` hostnames remain unverified.

## Routes, query strings, and glossary anchors

The current `.tech` site serves `/001-gc-pointers/`. An HTTP request to that article with `?probe=a%2Fb&x=1` returned a same-host HTTPS 301 retaining the path and query. The locally generated routes remain `/001-gc-pointers/` and `/en/001-gc-pointers/`; domain cutover requires no article route changes.

The rendered article contains glossary fragment IDs including `g-gogc`, `g-gctrace`, `g-pprof`, `g-metrics`, `g-median`, and `g-log`. Fragments are client-side and are not sent in HTTP requests. A redirect `Location` with the same path/query and no fragment lets browsers retain the original fragment; verify this in a browser as well as checking the HTTP `Location` header.

## Recommended 301 design

1. Keep GitHub Pages as the serving endpoint for `go.suvorovartem.ru`.
2. Reuse the existing Caddy service on `RU-VMNANO` for `go.faustze.tech` and `go.faustze.ru`. Add explicit host blocks that issue `301` to `https://go.suvorovartem.ru{uri}`. Do not rely on the existing apex `faustze.ru` block to match a `go.` subdomain.
3. After an approved change, point both legacy hostnames at `RU-VMNANO` using DNS records supported by its public IPv4/IPv6. Replace the current `go.faustze.tech` CNAME (a hostname cannot simultaneously be a CNAME and A/AAAA at the same owner name). Create DNS for `go.faustze.ru`, which currently has none.
4. Ensure Caddy can obtain and renew certificates for both legacy names on ports 80/443. Redirect HTTPS only after valid certificates are served; keep HTTP 301 too.
5. Do not create new servers. Do not direct legacy domains to GitHub Pages expecting Pages to redirect: Pages has one configured custom domain and currently serves the old `.tech` site.

The target DNS should follow the GitHub Pages custom-domain instructions for this repository. Do not guess A/AAAA/CNAME records from memory; confirm the current Pages instructions and DNS ownership when the implementation is authorized.

## Cutover sequence (future authorized change)

1. Confirm ownership/access for the `suvorovartem.ru`, `faustze.tech`, and `faustze.ru` DNS zones; confirm RU-VMNANO public address, inbound 80/443, Caddy version/config validation, and certificate automation. Keep TTLs at or below the observed 600 seconds before the window if the DNS owner can do so in advance.
2. Prepare and review Caddy host rules for both old `go.` names, preserving `{uri}`; validate the config and reload during an approved change. Do not enable the DNS cutover until the endpoint is ready.
3. Point `go.suvorovartem.ru` at GitHub Pages and set Pages custom domain to that hostname. Wait for DNS propagation, Pages domain verification, certificate approval, HTTPS enforcement, and a successful deploy. Verify new home/article routes and canonical/sitemap/robots before sending traffic.
4. Point both old `go.` names to RU-VMNANO. Allow Caddy to obtain certificates; verify HTTP and HTTPS 301 for home, article, English route, encoded query, and both old hosts. Check one-hop `Location` exactly targets the new HTTPS host.
5. Browser-check `#g-gogc` and another glossary fragment after redirect. Keep legacy domains and redirect service active indefinitely or for the agreed retention period. Keep Issue #7 open until the owner accepts live HTTPS/301 smoke on both legacy domains.

## Rollback

If the new Pages host or certificate fails before redirects are enabled, restore the Pages custom domain to `go.faustze.tech` and restore its previous CNAME `go.faustze.tech -> faustze.github.io.`. Keep the old Pages deployment available; this is the only prior DNS record observed for the three names. `go.faustze.ru` was NXDOMAIN before cutover, so its rollback target is to remove the newly added `go.` records/redirect route unless the owner chooses another safe holding state.

If redirects are already live and new Pages is unhealthy, restore Pages to the old `.tech` hostname first, restore the `.tech` CNAME to GitHub Pages, and disable the legacy `.tech` redirect route only after that DNS change has propagated. Keep the `.ru` redirect disabled or return it to the agreed holding state. Account for the observed 600-second negative TTL and resolver caches. Do not delete the old Pages content or domain ownership during recovery.

## Blockers and risks

- Target and `.ru` legacy `go.` names are currently NXDOMAIN; neither can pass live HTTPS smoke yet.
- Only `go.faustze.tech` is verified in Pages, and it is the only SAN in the current Pages certificate.
- RU-VMNANO has the right existing Caddy shape, but no `go.` rules; DNS, public ingress/firewall and ACME certificate issuance for these hostnames are unverified.
- The existing apex `faustze.ru` redirect is to `suvorovartem.ru`, not `go.suvorovartem.ru`; it is not the desired destination.
- `go.faustze.tech` currently points directly to GitHub Pages. DNS must be changed before Caddy can receive requests for that host.
- Certificate issuance can lag DNS changes. Do not enforce HTTPS or announce completion until certificates and external smoke checks succeed.
- Rollback for `go.faustze.ru` has no prior DNS record to restore; agree on its post-rollback state before cutover.
- A permanent redirect is cacheable. Validate destination and route mapping before enabling 301, and keep the old content/hosting available for rollback.

## Live smoke commands (run after authorized cutover)

Run from a host outside the server/network path, with DNS resolving normally:

```sh
for host in go.faustze.tech go.faustze.ru; do
  for url in \
    "http://${host}/" \
    "https://${host}/" \
    "https://${host}/001-gc-pointers/" \
    "https://${host}/en/001-gc-pointers/" \
    "https://${host}/001-gc-pointers/?probe=a%2Fb&x=1"; do
    curl --path-as-is -sS -o /dev/null -D - --max-redirs 0 "$url"
  done
done

for host in go.faustze.tech go.faustze.ru go.suvorovartem.ru; do
  echo | openssl s_client -connect "${host}:443" -servername "$host" \
    -verify_return_error -showcerts 2>&1 | grep -E 'subject=|issuer=|Verify return code|Verification:'
done

for host in go.suvorovartem.ru go.faustze.tech go.faustze.ru; do
  dig +noall +answer "$host" A
  dig +noall +answer "$host" AAAA
  dig +noall +answer "$host" CNAME
done
```

Acceptance: old-host requests return exactly one `301`; `Location` begins `https://go.suvorovartem.ru`, preserves path and raw query (`a%2Fb&x=1`), and has no loop. The target returns valid HTTPS with a trusted complete chain and expected Pages content. In a browser, confirm glossary anchors such as `#g-gogc` survive. Run the same probes from more than one external network if available.
