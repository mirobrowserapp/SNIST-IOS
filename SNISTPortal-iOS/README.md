# SNIST Portal — iPhone app

The iPhone version of the SNIST Student Portal app. Same features as Android:
royal purple + gold icon, glowing opening animation, click sound on taps,
tiles that open "new windows" shown on top (with ‹ back and ✕ close),
downloads (fee receipts, grade sheets), "Can't reach the portal" screen,
SBI payment stays in the app, UPI/phone links open the right app.
Students log in on SAP's own page — the app never sees passwords.

On iPhone there is no back button: **swipe from the left edge** to go back.
Downloaded files are in **Files › On My iPhone › SNIST Portal**.

---

## Option A — No Mac (GitHub builds it, Sideloadly installs it from Windows)

1. Make a new **private** GitHub repository (e.g. `SNIST-iOS`).
2. Upload everything in this folder. The hidden `.github` folder doesn't upload by
   drag-and-drop — create `.github/workflows/build-ipa.yml` with **Add file → Create new file**
   and paste the contents of that file.
3. **Actions** tab → **Build iPhone app (IPA)** → wait ~5–8 minutes for the green tick.
4. Open the run → **Artifacts** → download **SNIST-Portal-iPhone-IPA** → unzip → `SNIST-Portal.ipa`.
5. On your Windows PC install **iTunes** (from apple.com, not Microsoft Store) and **Sideloadly** (sideloadly.io).
6. Connect the iPhone by USB → open Sideloadly → drag in the `.ipa` → enter your Apple ID → **Start**.
7. On the iPhone: **Settings → General → VPN & Device Management** → trust your Apple ID.
   On iOS 16+ also turn on **Settings → Privacy & Security → Developer Mode**.

With a free Apple ID the app works for **7 days**, then re-install with Sideloadly.

## Option B — With a Mac

1. Open `SNISTPortal.xcodeproj` in Xcode (15 or newer).
2. Click the project → **Signing & Capabilities** → choose your **Team** (sign in with your Apple ID).
   If the bundle ID is taken, change `com.mivaan.snistportal` to something unique.
3. Connect the iPhone, select it at the top, press **▶ Run**.

## Share with students (needs Apple Developer account, $99/year)
Archive in Xcode → upload to App Store Connect → **TestFlight** (up to 10,000 testers)
or submit to the App Store. Get SNIST's written permission first, and don't use
"SAP" or "Fiori" in the App Store name.

## Change things
| What | Where |
|---|---|
| Portal address | `homeURL` in `SNISTPortal/ViewController.swift` |
| Name under the icon | `CFBundleDisplayName` in `SNISTPortal/Info.plist` |
| Icon | `SNISTPortal/Assets.xcassets/AppIcon.appiconset/AppIcon.png` (1024×1024) |
| Background colour | `SNISTPortal/Assets.xcassets/Brand.colorset` |
| Tap sound | `SNISTPortal/tap.wav` |
