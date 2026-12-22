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

## M1.2 read-only cutover preflight (2026-12-22)

### RU-VMNANO address and ingress

- RU-VMNANO has public IPv4 `77.91.74.182` on its `enp3s0` interface. Public DNS for the apex domains `suvorovartem.ru`, `faustze.ru`, and `faustze.tech` currently returns that same IPv4, TTL 600 seconds.
- An external TCP probe to `77.91.74.182:80` and `:443` succeeded. This proves current public TCP reachability from the audit runner; it does not identify which firewall rule/provider permits it.
- No global IPv6 address was present on the server. The only IPv6 shown was a Tailscale ULA (`fd7a:...`), not a public address. Apex DNS returned no AAAA records. Do not publish an AAAA for the new redirects unless a public IPv6 endpoint is separately established and tested.
- Caddy and the `faustze-tech-web` container were running. `caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile` passed. This was validation only; no reload or config change was performed.

### Caddy source and safe-change boundary

- The running Caddy container mounts host files read-only: `/home/ubuntu/faustze-tech/Caddyfile` to `/etc/caddy/Caddyfile`, and `/home/ubuntu/faustze-tech/sites` to `/etc/caddy/sites`. The top-level file imports `sites/*.caddy`; the existing route file is `/home/ubuntu/faustze-tech/sites/portfolio.caddy`.
- Compose project working directory is `/home/ubuntu/faustze-tech`. The running container labels list Compose files `/home/ubuntu/faustze-tech/compose.yaml` and `/home/ubuntu/archives/caddy-preupgrade-20261220-103447/caddy-upgrade.yaml`. The Caddy service publishes 80/443 and persists `/data` and `/config` in named volumes.
- No Git worktree was found in `/home/ubuntu/faustze-tech` or under `/home/ubuntu` to depth 3; no GitHub repository/source for the deployed Caddy configuration was identified. The mounted source appears to be host-managed files, with backups present in dated directories. Do not assume a `git pull` deployment path.
- `ubuntu:ubuntu` owns the Caddyfile and route files; SSH read access to RU-VMNANO worked. The current deployment/reload runbook and the exact intended Compose invocation were not found. Container labels include a dated archived Compose overlay, so a future operator must confirm why it remains part of the active project before using Compose to recreate anything.
- `caddy list-modules` showed the ACME issuer but no `dns.providers.*` module. A SpaceWeb DNS-01 pre-issuance path is therefore not available in the currently running Caddy binary based on this check.
- Candidate safe procedure, **not executed or confirmed as the established runbook**: make a timestamped copy of the exact route file; add only the two explicit redirect host blocks; validate with the same effective Caddyfile and active Compose file set; inspect the adapted configuration; use Caddy's graceful `reload` (not a container recreation) and check logs/health; externally verify both hostnames. Roll back by restoring the saved file and gracefully reloading. A concrete approved implementation needs the operator to confirm the active Compose invocation, backup retention, access method, and rollback owner first.

### Prepared redirect configuration and commands

The proposed snippet is committed at [`ops/caddy/go-domain-redirects.caddy`](../ops/caddy/go-domain-redirects.caddy). It defines explicit HTTP and HTTPS listeners for both old names, each returning a direct 301 to `https://go.suvorovartem.ru{uri}`. A read-only `caddy adapt` using the running Caddy binary produced one `:80` and one `:443` server; both match the two old hostnames and each contains a single 301 handler with `Location: https://go.suvorovartem.ru{http.request.uri}`. No file was installed, no reload was run, and no DNS/TLS state changed.

After explicit production-change authorization, the operator can use this sequence from the repository root. It stages the file over SSH, backs up an existing route file or records that it was absent, installs it into the imported `sites/*.caddy` directory, validates the complete active Caddyfile, then gracefully reloads the existing process. It does not recreate the container. Validation failure means do not reload; restore/remove the new file and leave the running config untouched.

```sh
# From the local repository root; candidate is staged outside the imported sites/*.caddy glob.
scp ops/caddy/go-domain-redirects.caddy ru-vmnano:/home/ubuntu/go-domain-redirects.caddy.candidate

# On RU-VMNANO as ubuntu:
cd /home/ubuntu/faustze-tech
set -eu
file=sites/go-domain-redirects.caddy
stamp=$(date -u +%Y%m%dT%H%M%SZ)
if [ -e "$file" ]; then
  backup="$file.bak.$stamp"
  cp -a "$file" "$backup"
  echo "Saved previous file at $backup"
else
  backup="ABSENT:$file"
  echo "Previous file was absent; rollback removes $file"
fi
install -o ubuntu -g ubuntu -m 0644 /home/ubuntu/go-domain-redirects.caddy.candidate "$file"

# Use both Compose files recorded in the running container labels.
docker compose -f compose.yaml \
  -f /home/ubuntu/archives/caddy-preupgrade-20261220-103447/caddy-upgrade.yaml \
  exec -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile

# Only after validation succeeds:
docker compose -f compose.yaml \
  -f /home/ubuntu/archives/caddy-preupgrade-20261220-103447/caddy-upgrade.yaml \
  exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
```

Rollback the route file and gracefully reload the old config; use the exact backup path printed above:

```sh
cd /home/ubuntu/faustze-tech
set -eu
file=sites/go-domain-redirects.caddy
# If a previous file existed:
cp -a "$file.bak.YYYYMMDDTHHMMSSZ" "$file"
# If it was absent before this change, use this instead:
# rm -f "$file"
docker compose -f compose.yaml \
  -f /home/ubuntu/archives/caddy-preupgrade-20261220-103447/caddy-upgrade.yaml \
  exec -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
docker compose -f compose.yaml \
  -f /home/ubuntu/archives/caddy-preupgrade-20261220-103447/caddy-upgrade.yaml \
  exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
```

Do not use `docker compose up`, restart, recreate, or change the host firewall for this route-only update. Confirm Caddy logs and external smoke after reload. These commands are prepared for an owner/operator; none were executed as part of discovery.

### DNS provider and account access

- Authoritative NS for all three apex zones (`suvorovartem.ru`, `faustze.ru`, `faustze.tech`) are SpaceWeb: `ns1.spaceweb.ru`, `ns2.spaceweb.ru`, `ns3.spaceweb.pro`, `ns4.spaceweb.pro`; observed SOA TTL is 600 seconds. Their SOA primary is `ns1.spaceweb.ru` and responsible mailbox field is `dns1.sweb.ru`.
- This identifies the authoritative DNS provider, not necessarily the registrar. Registrar ownership was not established.
- No SpaceWeb DNS API/connector or verified DNS control-panel session was available in this preflight. Access to edit all three zones is **not confirmed**. Do not treat SSH access to RU-VMNANO or read access to GitHub as DNS authority.
- Existing apex A records provide the RU-VMNANO IPv4 endpoint. Current `go.faustze.tech` is separately a CNAME to GitHub Pages. `go.faustze.ru` and `go.suvorovartem.ru` remain NXDOMAIN.
- GitHub's current Pages guidance for a custom subdomain is to set the custom domain in repository Pages settings and create a CNAME directly to the account/org `github.io` host, without a repository path. For this repository that target appears to be `faustze.github.io`; confirm in the Pages UI before cutover. See [GitHub Docs: Managing a custom domain](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site).

### Access needed before an implementation window

1. Confirm owner/operator access to the SpaceWeb account/zones for all three apex domains, or arrange an authorized DNS operator. No credentials should be sent in chat.
2. Confirm the RU-VMNANO operator responsible for Caddy and provide the approved maintenance/reload path. SSH was available to this session as `ubuntu`; this is discovery evidence, not authorization to change production.
3. Identify/establish versioned source or a controlled backup/change record for `/home/ubuntu/faustze-tech/sites/*.caddy`. The current host directory is not a Git checkout.
4. Confirm public IPv6 policy (current preflight found no public IPv6) and GitHub Pages owner access for setting/verifying the target custom domain.
5. Obtain explicit cutover authorization before making any DNS, Pages, Caddy, firewall, or TLS changes.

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

1. Confirm DNS account/zone access, the RU-VMNANO Caddy operator, backup/change record, GitHub Pages owner access, and explicit change authorization. Confirm public endpoint `77.91.74.182`, TCP 80/443, and that no public IPv6 endpoint exists. Keep TTLs at or below the currently observed 600 seconds before the window if the DNS owner can do so in advance.
2. Prepare and review Caddy host rules for both old `go.` names, preserving `{uri}`. Confirm the exact active Compose files (including the dated overlay label), create a timestamped backup, validate the config, inspect adapted routes, and use the agreed graceful reload procedure. Do not enable DNS cutover until the endpoint is ready.
3. Point `go.suvorovartem.ru` at GitHub Pages and set Pages custom domain to that hostname. Wait for DNS propagation, Pages domain verification, certificate approval, HTTPS enforcement, and a successful deploy. Verify new home/article routes and canonical/sitemap/robots before sending traffic.
4. Point both old `go.` names to RU-VMNANO. Allow Caddy to obtain certificates; verify HTTP and HTTPS 301 for home, article, English route, encoded query, and both old hosts. Check one-hop `Location` exactly targets the new HTTPS host.
5. Browser-check `#g-gogc` and another glossary fragment after redirect. Keep legacy domains and redirect service active indefinitely or for the agreed retention period. Keep Issue #7 open until the owner accepts live HTTPS/301 smoke on both legacy domains.

### Operator checklist

- [ ] Merge/release the site code that writes `go.suvorovartem.ru` into the Pages artifact only after its review is accepted; verify the generated routes and SEO output in the deployed artifact.
- [ ] Confirm SpaceWeb zone access for all three apex domains, GitHub Pages owner access, RU-VMNANO operator, public IPv4 `77.91.74.182`, no public IPv6, maintenance window, and rollback owner.
- [ ] Stage and review [`ops/caddy/go-domain-redirects.caddy`](../ops/caddy/go-domain-redirects.caddy). Follow the backup/validate/reload commands above; do not reload before new Pages HTTPS is known healthy if minimizing the old `.tech` outage is the priority.
- [ ] Configure Pages for `go.suvorovartem.ru` following current GitHub guidance, and publish a SpaceWeb CNAME `go.suvorovartem.ru -> faustze.github.io` (confirm exact Pages target in Settings).
- [ ] Wait for Pages DNS/domain verification, approved certificate, HTTPS enforcement, successful deployment, and external HTTPS checks of `/`, `/001-gc-pointers/`, `/en/001-gc-pointers/`, and `/sitemap.xml`.
- [ ] Replace the current `go.faustze.tech` CNAME with A `77.91.74.182` (do not add AAAA; no public IPv6 was found). Create A `go.faustze.ru -> 77.91.74.182` (no AAAA). Use TTL 600 or lower if available. These records are planned values, not changes made.
- [ ] Verify Caddy obtains trusted TLS for both legacy names. For each old host, check HTTP and HTTPS 301 and exact destination/path/query. Confirm no loops and one redirect hop.
- [ ] Browser-check glossary anchors `#g-gogc` and `#g-metrics`, then verify `Issue #7` remains open until both host smoke checks are accepted.
- [ ] Keep old Pages content, the pre-change `.tech` DNS record, a copy of the old Pages setting, and Caddy route backup documented for rollback.

### Exact intended SpaceWeb DNS edits

These are planned manual records only; none were applied. Use TTL 600 seconds (current observed zone TTL), or a lower value if SpaceWeb permits and it is lowered in advance.

| Name in zone | Action | Type | Value | TTL | Notes |
| --- | --- | --- | --- | --- | --- |
| `go` in `suvorovartem.ru` | Add | CNAME | `faustze.github.io.` | 600s | Create only after confirming the exact Pages default hostname in repository Settings. No A/AAAA should coexist at this owner name. |
| `go` in `faustze.tech` | Replace | A | `77.91.74.182` | 600s | Delete current CNAME `faustze.github.io.` first; a CNAME cannot coexist with A/AAAA. Do not add AAAA. |
| `go` in `faustze.ru` | Add | A | `77.91.74.182` | 600s | `go.faustze.ru` currently has no record. Do not add AAAA. |

In the SpaceWeb UI, use host/owner `go` within each apex zone. Keep unrelated apex and `www` records unchanged. GitHub currently reports the Pages CNAME value `faustze.github.io`; follow its current custom-domain UI and [official subdomain instructions](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site) for exact ordering and ownership verification.

## Rollback

If the new Pages host or certificate fails before redirects are enabled, restore the Pages custom domain to `go.faustze.tech` and restore its previous CNAME `go.faustze.tech -> faustze.github.io.`. Keep the old Pages deployment available; this is the only prior DNS record observed for the three names. `go.faustze.ru` was NXDOMAIN before cutover, so its rollback target is to remove the newly added `go.` records/redirect route unless the owner chooses another safe holding state.

If redirects are already live and new Pages is unhealthy, restore Pages to the old `.tech` hostname first, restore the `.tech` CNAME to GitHub Pages, and disable the legacy `.tech` redirect route only after that DNS change has propagated. Keep the `.ru` redirect disabled or return it to the agreed holding state. Account for the observed 600-second negative TTL and resolver caches. Do not delete the old Pages content or domain ownership during recovery.

## Blockers and risks

- Target and `.ru` legacy `go.` names are currently NXDOMAIN; neither can pass live HTTPS smoke yet.
- Only `go.faustze.tech` is verified in Pages, and it is the only SAN in the current Pages certificate.
- RU-VMNANO has the right existing Caddy shape, but no `go.` rules; DNS, public ingress/firewall and ACME certificate issuance for these hostnames are unverified.
- The existing apex `faustze.ru` redirect is to `suvorovartem.ru`, not `go.suvorovartem.ru`; it is not the desired destination.
- `go.faustze.tech` currently points directly to GitHub Pages. DNS must be changed before Caddy can receive requests for that host.
- DNS zone control-panel access is not confirmed despite all three zones being hosted authoritatively at SpaceWeb.
- The mounted Caddy source is not a Git worktree and no GitHub source repo or established reload/rollback runbook was found. Active Compose labels include a dated archived overlay; the exact deployment invocation must be confirmed before any restart/recreate.
- No public IPv6 address or AAAA endpoint exists for RU-VMNANO; IPv6 redirect service cannot be promised.
- Certificate issuance can lag DNS changes. Do not enforce HTTPS or announce completion until certificates and external smoke checks succeed.
- Changing the sole GitHub Pages custom domain from `.tech` to the new `.ru` removes Pages' custom-domain association with the old hostname. A short `.tech` outage is possible while the new Pages certificate is provisioned and while `.tech` DNS caches move to RU-VMNANO. Caddy cannot serve the HTTPS redirect for `.tech` before it has a valid certificate. No zero-downtime/pre-issued-certificate path was verified; DNS-01 capability/credentials are not established. Coordinate a maintenance window and communicate the expected interruption.
- The running Caddy binary has no DNS provider module, so pre-issuing the legacy `.tech` certificate via SpaceWeb DNS-01 is not currently available. After moving `.tech` DNS to RU-VMNANO, HTTP redirects can work before ACME completes, but HTTPS can be temporarily unavailable or present a non-matching certificate. New `go.suvorovartem.ru` Pages DNS/certificate health must be confirmed before switching the old host.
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
