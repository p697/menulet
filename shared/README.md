# Recipe edition

The catalog in `Kit/Sources/Catalog/Resources` owns the recipes, localized names, methods and ingredient IDs. The artwork lives under `Kit/Sources/Ink/Resources/Coast`. The checked-in edition adds the native spirit family, estimated alcohol band, cover order, light picks and ten quick ingredients. To refresh it after changing the catalog or the native classifier, run `UPDATE_EDITION=1 swift test --package-path Kit --filter RecipeShelfTests.sharedEdition` on macOS. Without the environment variable that test checks for drift.

For each version, match distinct required ingredients, excluding ice and optional items. A near miss has exactly one missing ingredient and at least one in hand. Deduplicate by cocktail only after matching. A complete version wins over all partial ones. No saved cabinet, substitutions, user creations or preferences enter this public data. The native and web tests use gin and tonic water as a shared example.
