# Menulet website

The Worker serves localized home and recipe pages, support, legal information, sitemaps, Universal Links and Android App Links. The build derives the site catalog from the apps' bundled data.

From this directory, run `npm run check` to build the assets and run the route, localization, privacy, SEO and analytics tests. Install dependencies with `npm ci --prefix ../server/worker`, then run `npm run dev` or `npm run dry-run`.

An official build sets `MENULET_SITE_OPERATOR` and the optional public analytics token in the ignored `Config/Local.xcconfig` at the repository root. For deployment, supply an ignored sibling `wrangler.production.jsonc` containing the intended account and domain bindings. Review the website's public hostname, association files, service links and privacy text before using it for a different product.

The standalone mainland introduction is rendered to `.generated/mainland.html` when `MENULET_MAINLAND_OPERATOR` and `MENULET_MAINLAND_ICP` are supplied in the local settings.

## Recipe browsing and sharing

`/explore` serves a localized illustrated cover and a plain HTML recipe index. The interactive reader loads one language of the public catalog, filters it locally, and renders in batches of 24. Favorites stay in the browser's local storage. A draft menu stays in the tab's session storage. Either feature works in memory if storage is unavailable.

`/m/mojito,gin_tonic` is an example public menu. The path preserves up to 12 distinct published recipe IDs. The page works without JavaScript, carries no private notes or user identifier and requests no indexing. Anyone with the URL can see those selections. The native classification export and refresh command are documented in [shared](../shared/README.md).
