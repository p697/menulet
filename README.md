# Menulet · 小酒单

Menulet helps you find cocktails you can make with the bottles you have, follow a recipe, keep a tasting journal and share a menu. The iPhone, iPad and Android apps ship the same offline catalog in 19 languages. The [website](https://menulet.app) publishes the recipe directory and shareable recipe pages.

In the [Coast bar](docs/design/coast.md), you can practice pouring and mixing, follow clues from guests, or save a variation as your own recipe. The guest menu lets friends choose drinks and shows the host how much of each ingredient to prepare.

## Run locally

| Component | Requirements | First steps |
| --- | --- | --- |
| iOS and iPadOS | macOS, Xcode 27.2 with the Metal Toolchain, XcodeGen, an iOS 18 or later simulator | Run `xcodegen generate` at the repository root. Open `Xiaojiudan.xcodeproj`, select the Xiaojiudan scheme and a simulator, then Run. The XiaojiudanStoreKit scheme includes a local purchase catalog. |
| Android | JDK 17, Android SDK 36 and Build Tools 36.0.0 | Set `ANDROID_HOME`, open `android/` in Android Studio, or run `./gradlew :app:installDebug` from that directory with an emulator running. |
| Website | Node.js 22.22 or newer | Run `npm --prefix site run check`. For the local preview, install the Worker dependencies and run `npm --prefix site run dev`. |
| Recognition service | Node.js and Wrangler (pinned in the lockfile) | Run `npm ci --prefix server/worker`. See [service setup](server/README.md) for local tests and deployment settings. |

## Where to make changes

Read the [Menulet design guide](docs/design/studio.md) before editing screens, artwork, menus or exported cards. Run `python3 scripts/validate-design.py` before submitting UI changes.

- **App/** contains the SwiftUI app, widget, persistence, StoreKit integration and UI tests. **Kit/** contains the catalog, recipe matching, rendering, screens and scanning modules.
- **android/** contains the Kotlin model, Room storage, Jetpack Compose screens, local text recognition and Play Billing. The app packages catalog data and artwork directly from Kit.
- **site/** serves multilingual pages and recipe links. **server/worker/** implements the separate, authenticated iOS photo-recognition service. Android uses on-device text recognition.
- **scripts/** contains catalog validation, build checks, backup interoperability tools and asset preparation. See the [catalog contribution guide](docs/content-guide.md) before editing recipes.

## Testing

Run `python3 scripts/validate-catalog.py` for catalog validation. On Android, run `./gradlew :core:test :app:testDebugUnitTest` and `./gradlew :app:connectedDebugAndroidTest` with a disposable emulator. On iOS, run the XiaojiudanStoreKit test action on a simulator. UI tests can replace local app data, so use a test device.

Production signing and cloud accounts are configured by the distributor. Simulator builds run without a signing identity. Third-party builds that use iCloud, App Groups, StoreKit, Play Billing, or App Attest need their own identifiers and entitlements. The official app's identifiers remain in the project for update and data compatibility.

## Analytics

Self-built clients start with analytics disabled. Distributors can create an ignored `Config/Local.xcconfig` with `MENULET_POSTHOG_TOKEN = phc_...` to enable the explicit events in release builds. The website uses the same file at build time and limits capture to the official host. iOS simulators and Debug apps do not send events. See [the privacy policy](https://menulet.app/privacy) for official builds.

## License

Menulet's original application and service code is available under the [MIT license](LICENSE). See [asset and third-party notices](NOTICE.md) for the catalog, fonts, sounds, illustrations and brand marks.
