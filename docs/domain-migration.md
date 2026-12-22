# Domain migration runbook

The generated site uses `https://go.suvorovartem.ru` as its canonical origin. Existing paths, including `/en/`, article paths, and fragment identifiers, remain unchanged. GitHub Pages serves only the new custom domain after its repository setting and DNS are changed by the owner.

Only the default-language pages and translations marked `translation = "manual"` are indexable. Machine translations and fallback pages point their canonical URL at the default-language page, have no `hreflang`, and are omitted from `sitemap.xml`. A manually reviewed translation gets a self-canonical URL, reciprocal `hreflang` links to reviewed language variants, and a sitemap entry.

## Old-domain redirects

GitHub Pages does not provide a per-host redirect rule for a custom domain. Keep `go.faustze.tech` and `go.faustze.ru` on redirect-capable hosting after moving the new site. The redirect service must:

1. Have valid HTTPS certificates for both old hostnames and accept HTTP and HTTPS requests.
2. Return `301` with `Location: https://go.suvorovartem.ru` plus the original request-target (path and query string), without decoding/re-encoding it. For example, `/en/001-gc-pointers/?from=old#section` redirects to the same path and query. Browsers do not send fragments to servers; the browser retains a fragment when following a redirect if the `Location` has no fragment.
3. Avoid redirecting the new host and avoid redirect loops. Keep article and language routes unchanged.

Use a host-level redirect service or web server with one rule for each legacy hostname. A generic rule is `https://go.suvorovartem.ru$request_uri` (Nginx) or the equivalent “preserve path and query” setting in the chosen provider. Configure TLS before switching DNS, then verify both HTTP and HTTPS on both legacy hosts with `curl -I` for `/`, an article, `/en/`, and a query string. Confirm one 301 hop and the exact `Location`.

## Cutover and rollback

1. Merge this PR only after review. Set the GitHub Pages custom domain to `go.suvorovartem.ru` and provision its DNS records using the current GitHub Pages instructions. Do not remove the legacy DNS/hosting.
2. Wait for HTTPS on the new hostname. Check the home page, article charts, canonical/hreflang, sitemap, and robots over HTTPS.
3. Enable old-host redirects only after the new host is healthy. Run the smoke checks above from outside the deployment network.
4. Keep redirects and old domain ownership active. Rollback by restoring the previous Pages custom domain/DNS and disabling the redirect rules; retain the old site content until the new host and redirects pass verification.

This repository change cannot verify live DNS, certificates, GitHub Pages settings, or 301 behavior. Migration is not complete until the external HTTPS/301 smoke checks pass.
