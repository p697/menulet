# Menulet website

The Worker serves localized home and recipe pages, support, legal information, sitemaps, Universal Links and Android App Links. The build derives the site catalog from the apps' bundled data.

From this directory, run `npm run check` to build the assets and run the route, localization, privacy, SEO and analytics tests. Install dependencies with `npm ci --prefix ../server/worker`, then run `npm run dev` or `npm run dry-run`.

An official build sets `MENULET_SITE_OPERATOR` and the optional public analytics token in the ignored `Config/Local.xcconfig` at the repository root. For deployment, supply an ignored sibling `wrangler.production.jsonc` containing the intended account and domain bindings. Review the website's public hostname, association files, service links and privacy text before using it for a different product.

The standalone mainland introduction is rendered to `.generated/mainland.html` when `MENULET_MAINLAND_OPERATOR` and `MENULET_MAINLAND_ICP` are supplied in the local settings.

## Recipe browsing and sharing

`/explore` serves a localized illustrated cover and a plain HTML recipe index. The interactive reader loads one language of the public catalog, filters it locally, and renders in batches of 24. Favorites stay in the browser's local storage. A draft menu stays in the tab's session storage. Either feature works in memory if storage is unavailable.

`/m/mojito,gin_tonic` is an example public menu. The path preserves up to 12 distinct published recipe IDs. The page works without JavaScript, carries no private notes or user identifier and requests no indexing. Anyone with the URL can see those selections. The native classification export and refresh command are documented in [shared](../shared/README.md).

## Homepage artwork

Link previews use the AI-generated coastal illustration. The homepage itself opens on a native cocktail pour. The two scenic backgrounds are compressed copies of the app’s Coast artwork. The seven localized views per language come from the iOS simulator with sample data, including a freestyle Garibaldi and the Margarita film paused during straining. Capture the iPad view upright and let the Metal frames finish drawing before saving the phone views.

Keep WebP dimensions and byte lengths in `showcase-sources.json` in sync with the assets. The homepage uses them for layout and cache versioning. Featured drinks use the same catalog plates as the reader.

## Homepage pours

The hero uses the app’s Metal film renderer, without simulator chrome or baked-in captions. It loads a muted H.264 clip when the glass comes into view, pauses offscreen and holds the finished drink for 2.1 seconds. The browser uses localized catalog text and exported millisecond cues. Reduced motion and data saver start on a still. With JavaScript disabled the illustrations link to recipes.

To refresh from the repository root on macOS with Xcode, Metal, ffmpeg with libx264 and cwebp, build the macOS Kit target and run the offline exporter in an empty scratch directory.

```sh
swift build --package-path Kit --target Screens
scripts/animation/atelier-films/render .agent-scratch/film-proof
```

Review the three films and both WebP stills per drink. Copy the MP4 and WebP files into `site/public/films` and the matching JSON timelines into `site/films` together. The exporter renders at 720 × 960 and 30 fps. The build caps each clip at 4 MiB and derives versioned URLs and byte lengths from the files. Run `npm --prefix site run check` and verify a byte-range request plus inline playback before release.
