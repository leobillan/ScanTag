# ScanTag (Open Source)

<p align="center">
  <img src="docs/assets/logo.png" width="112" alt="ScanTag Rounded Logo" />
</p>

<p align="center">
  <strong>AR 3D Room Scanner, Particle Point Cloud &amp; Cloud AI Price Tagger</strong><br/>
  Native <strong>Samsung One UI (Galaxy S25 120Hz)</strong> &amp; Native <strong>iPhone Liquid Glass (.ipa)</strong>
</p>

<p align="center">
  <a href="https://leobillan.github.io/ScanTag/">Website</a> •
  <a href="https://github.com/leobillan/ScanTag/releases/latest">Latest Release</a> •
  <a href="#easy-installation-tutorial">Install Guide</a> •
  <a href="CREDITS.md">Open-Source Credits</a>
</p>

---

## What is ScanTag?

**ScanTag** is an open-source spatial scanner that turns your phone into an interactive 3D room analyzer:

1. **Scan your entire room in 3D with glowing particles:** Walk or turn around the room to build a high-definition 3D point cloud (`250,000` points / `3 cm` voxels at `120Hz` on Samsung Galaxy S25 OpenGL ES 3.0; `SceneKit` + `SCNParticleSystem` on iPhone).
2. **Save &amp; Revisit your room anytime:** Save the scanned room locally (`saved_room.ply`) and tap **Revisit** whenever you want to fly around, orbit, pinch-to-zoom, and inspect your room in 3D.
3. **Cloud Vision AI Object &amp; Price Detection:** Instead of weak local-only labels, ScanTag sends a snapshot to **Cloud Vision AI** (**Gemini 2.5 Flash**, **OpenAI GPT-4o-mini**, or **OpenRouter**) to recognize exact products — for example, a **Bambu Lab P2S** 3D printer, monitor, headphones, or desk gear — and draws **circled price tags** (`✦ Bambu Lab P2S • €799`) directly on screen.
4. **Live Internet Price Sheet:** Tap any circled price tag to open an in-app bottom sheet (`WebView` / `WKWebView`) comparing live prices on the internet without leaving ScanTag.

---

## Easy Installation Tutorial

### Option A — Android (Samsung Galaxy S25 / One UI)

1. Open the **[Releases page](https://github.com/leobillan/ScanTag/releases/latest)** on your phone and download **`ScanTag-vX.Y.Z-GalaxyS25.apk`**.
2. Tap the downloaded `.apk` file in your browser or **My Files → Downloads**.
3. If Samsung / Google Play Protect prompts *"Blocked by Play Protect"* or *"Install unknown apps"*, tap **More details → Install anyway** (or allow your browser in *Settings → Apps → Special access → Install unknown apps*).
4. Open **ScanTag**, grant **Camera** permission, tap **`⚙`** at the bottom right, and paste your **Gemini**, **OpenAI**, or **OpenRouter** API key to enable Cloud AI product &amp; price tagging.

---

### Option B — iPhone (iOS 18+ Liquid Glass `.ipa`)

ScanTag provides an **unsigned `.ipa`** (`ScanTag-vX.Y.Z-iOS-unsigned.ipa`) so you can install it on any iPhone without paying for an Apple Developer account.

#### Recommended IPA Installers
- **[SideStore](https://sidestore.io) (Recommended):** Refreshes apps wirelessly directly on your iPhone over Wi-Fi + WireGuard VPN after initial setup.
- **[AltStore](https://altstore.io):** Classic sideloader via macOS/Windows AltServer.
- **[Sideloadly](https://sideloadly.io):** Fast drag-and-drop USB installer for macOS &amp; Windows.
- **[TrollStore](https://github.com/opa334/TrollStore):** Permanent installation with no 7-day expiry (on supported iOS versions).

#### 4-Step iPhone Install Guide (SideStore / AltStore / Sideloadly)
1. Download **`ScanTag-vX.Y.Z-iOS-unsigned.ipa`** from the **[Releases page](https://github.com/leobillan/ScanTag/releases/latest)**.
2. **With SideStore / AltStore:** Share the `.ipa` file to **SideStore** (or **AltStore**) on your iPhone and wait for signing to finish.  
   **With Sideloadly:** Connect your iPhone via USB to your Mac/PC, drag `ScanTag-vX.Y.Z-iOS-unsigned.ipa` into Sideloadly, enter your Apple ID, and click **Start**.
3. On your iPhone, go to **Settings → General → VPN &amp; Device Management**, tap your Apple ID profile, and tap **Trust**.
4. Open **ScanTag**, tap the **⚙** gear button in the Liquid Glass bar, select your Cloud AI provider (`Gemini 2.5 Flash`, `OpenAI`, or `OpenRouter`), and paste your API key.

---

## Architecture &amp; Native Design

- **Android (`android/`):** Built with Kotlin, CameraX, `SensorManager` (`TYPE_ROTATION_VECTOR` 3×3 matrix), OpenGL ES 3.0, and TensorFlow Lite, styled strictly with the **Samsung One UI Native Design System** (`#000000` True OLED, `#17171A` `26dp` rounded cards, `#0381FE` One UI Blue, Galaxy AI `✦` pills, thumb-reachable bottom controls, and in-app Update Banner).
- **iOS (`ios/`):** Built with SwiftUI, AVFoundation, CoreMotion, SceneKit (`SCNParticleSystem`), and WebKit, styled with **Apple Liquid Glass** (`.ultraThinMaterial`, concentric `30pt` rounded viewport, specular highlights, floating glass pill bar).
- **Web (`docs/`):** One UI-styled portal + WebGL 3D point cloud viewer (`viewer.html`).

---

## Open-Source Credits

ScanTag builds on top of the open-source mobile &amp; spatial ecosystem. See [CREDITS.md](CREDITS.md) for full attributions (AndroidX CameraX, TensorFlow Lite, Material Components, Apple SceneKit/SwiftUI, Three.js / Transformers.js, SideStore / AltStore).
