# Menulet website

The Worker serves localized home and recipe pages, support, legal information, sitemaps, Universal Links and Android App Links. The build derives the site catalog from the apps' bundled data.

From this directory, run `npm run check` to build the assets and run the route, localization, privacy, SEO and analytics tests. Install dependencies with `npm ci --prefix ../server/worker`, then run `npm run dev` or `npm run dry-run`.

An official build sets `MENULET_SITE_OPERATOR` and the optional public analytics token in the ignored `Config/Local.xcconfig` at the repository root. For deployment, supply an ignored sibling `wrangler.production.jsonc` containing the intended account and domain bindings. Review the website's public hostname, association files, service links and privacy text before using it for a different product.

The standalone mainland introduction is rendered to `.generated/mainland.html` when `MENULET_MAINLAND_OPERATOR` and `MENULET_MAINLAND_ICP` are supplied in the local settings.
