# Builds and releases

Every platform is built by GitHub Actions from the Godot project in `godot/`.
All workflows install Godot 4.7.2 and only the export templates they need through
the shared composite action [`.github/actions/setup-godot`](../.github/actions/setup-godot/action.yml).

| Workflow | Runs on | Produces | Secrets |
| :-- | :-- | :-- | :-- |
| [Test](../.github/workflows/test.yml) | every push and pull request touching the game | smoke test (all menus, nuts, seasons, events), focus, TV remote and fairness tests | – |
| [Web](../.github/workflows/web.yml) | `main`, pull requests, `v*` tags | `pistachio-web` (game and [downloads page](#downloads-page)), deploy to [pistachio.rocks](https://pistachio.rocks/), PR previews | `FIREBASE_SERVICE_ACCOUNT` |
| [Windows](../.github/workflows/windows.yml) | `main`, pull requests, `v*` tags | `pistachio-windows` (`Pistachio.exe`) | – |
| [Desktop](../.github/workflows/desktop.yml) | `main`, pull requests, `v*` tags | `pistachio-linux` (x86_64), `pistachio-macos` (universal `.app`) | – |
| [Android](../.github/workflows/android.yml) | `main`, pull requests | `pistachio-android-debug` (debug APK for phones, tablets and TVs) | optional `ANDROID_DEBUG_KEYSTORE_BASE64` |
| [Android release](../.github/workflows/android-release.yml) | `v*` tags, manual | signed AAB (Google Play) + APK (download), upload to Google Play | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` |
| [iOS](../.github/workflows/ios.yml) | `v*` tags, manual | Xcode project, unsigned or signed `.ipa`, TestFlight upload | optional, see [iOS](#-ios-optional) |
| [Backend](../.github/workflows/backend.yml) | pushes and pull requests touching `functions/`, the Firebase config or the game | emulator tests of the online leaderboard (functions and Godot client), deploy of the functions and Firestore config from `main` | `FIREBASE_SERVICE_ACCOUNT` (with the [extra roles](#service-account-roles)) |

Every workflow can also be started by hand under **Actions → (workflow) → Run workflow**
once it is on the default branch. Artifacts are attached to each run.

## Cutting a release

1. Bump `GAME_VERSION` in `godot/scripts/consts.gd` and commit. High scores, on the device
   and on the world leaderboard, are kept per version, so a new version starts empty lists.
2. Tag and push:
   ```bash
   git tag v0.6.0
   git push origin v0.6.0
   ```
3. The tag runs the smoke test and then attaches these files to the GitHub release:

   | Workflow | File |
   | :-- | :-- |
   | Web | `Pistachio-web.zip` (the live site is deployed from `main`, not from tags) |
   | Windows | `Pistachio-windows-x86_64.zip` |
   | Desktop | `Pistachio-linux-x86_64.tar.gz`, `Pistachio-macos.zip` |
   | Android release | `Pistachio-android.apk` (signed; the AAB goes to the Google Play **internal** track as a **draft** and is not attached) |

   **iOS** builds the app and, with the Apple secrets set, uploads it to TestFlight.
   The GitHub release is created by whichever workflow gets there first.

   The file names carry no version, so
   `https://github.com/marvinrunge/pistachio-rocks/releases/latest/download/<file>` always
   serves the newest release. The [downloads page](#downloads-page) links there. A release
   only becomes "latest" once it is published (not a draft or pre-release); the first one
   needs the Android signing secrets, or the APK link stays "Coming soon".

Secrets are added under **Settings → Secrets and variables → Actions → New repository
secret**, or with the GitHub CLI (`gh secret set NAME`). Never commit keystores,
certificates or service-account keys.

---

## 🌐 Web and Firebase Hosting

`.github/workflows/web.yml` exports the `Web` preset (single-threaded, PWA) and publishes it
to [pistachio.rocks](https://pistachio.rocks/) on Firebase Hosting.

| Event | Jobs |
| :--- | :--- |
| Push to `main` touching `godot/`, CI or Firebase config; manual run on `main` | smoke test, export, boot check, deploy to the **live** channel |
| Pull request | export and boot check; pull requests from branches of this repository also get a Firebase **preview channel** (7 days), linked in a PR comment |
| Tag `v*` | smoke test, export, boot check, `Pistachio-web.zip` attached to the GitHub release |
| Manual run on another branch | export and boot check |

The boot check (`godot/platform/web/boot_check.cjs`) serves the build, opens it in headless
Chrome, waits for the start screen, starts a run and fails on console errors or a blank canvas.
It then runs `godot/platform/web/download_check.cjs` on the downloads page (see below).
Artifacts: `pistachio-web` (the site) and `pistachio-web-boot-check` (screenshots, console log).

### Downloads page

[pistachio.rocks/download](https://pistachio.rocks/download/) lists every build:
Android (phones and tablets), Fire TV and Android TV, Windows, macOS, Linux, and how to
play on iPhone and iPad (in Safari, added to the Home Screen). The page is
`godot/platform/web/download/index.html`; the export job copies it with the Fredoka font
and its licence to `builds/web/download/`.

- The links point to `releases/latest/download/<file>` on GitHub, so a new release needs
  no change to the page. In the browser the page asks the GitHub API for the latest
  release to show its version, date and file sizes, and marks files the release does not
  have as "Coming soon" (all of them until the first release).
- The visitor's own platform comes first, with a "For this device" badge (Fire TV and
  Android TV are told apart from phones by their user agent).
- `STORES` at the top of the script holds the store pages (Google Play, Amazon Appstore).
  They are empty; fill in a URL once the app is live there and the page shows the badge.
- `firebase.json` redirects `/download` to `/download/` and **`/apk`** to the latest
  `Pistachio-android.apk`. The short link is for typing on a TV remote, for example in
  the *Downloader* app on a Fire TV.
- The web game shows a **Get the app** button on the start screen that opens the page
  (not on iPhone and iPad, which play in the browser).

`download_check.cjs` opens the page with a mocked release (one file missing on purpose) as a
Fire TV and checks the font, the order of the cards, the links and sizes of released files and
that every link names a file a workflow uploads.

**Secret:** `FIREBASE_SERVICE_ACCOUNT`, the JSON key of a service account in the Firebase
project `pistachio-rocksgit-75387-5c432` with the roles *Firebase Hosting Admin*,
*API Keys Viewer* and (for previews) *Firebase Authentication Admin*. Without it the deploy
jobs are skipped with a notice.

```bash
P=pistachio-rocksgit-75387-5c432; SA=github-deploy@$P.iam.gserviceaccount.com
gcloud iam service-accounts create github-deploy --project "$P"
for r in roles/firebasehosting.admin roles/serviceusage.apiKeysViewer roles/firebaseauth.admin; do
  gcloud projects add-iam-policy-binding "$P" --member "serviceAccount:$SA" --role "$r"
done
gcloud iam service-accounts keys create key.json --iam-account "$SA"
gh secret set FIREBASE_SERVICE_ACCOUNT < key.json && rm key.json
```

Do not use `firebase init hosting:github`: it stores the key under a different secret name
and adds workflows of its own.

Deploying by hand:

```bash
godot --headless --path godot --export-release "Web" "$PWD/builds/web/index.html"
cp godot/platform/web/og-image.png godot/platform/web/sw.js builds/web/
mkdir -p builds/web/download
cp godot/platform/web/download/index.html godot/fonts/Fredoka.ttf godot/fonts/OFL.txt builds/web/download/
python3 -m http.server --directory builds/web   # test on http://localhost:8000
firebase deploy --only hosting
```

`firebase.json` serves every file with `Cache-Control: no-cache` (Godot's file names are not
content-hashed) and `.wasm` as `application/wasm`. The single-threaded export needs no
cross-origin isolation (COOP/COEP) headers. Returning players load the game from the PWA cache
and get a new version once they close all game tabs and open it again.

`sw.js` (from `godot/platform/web/`) retires the service worker of the old React version, which
was registered as `/sw.js` and kept serving its cached pages to returning players. Browsers
fetch that path to check for updates; the replacement deletes the old caches, unregisters
itself and reloads open tabs, which then load the Godot build. The current game never registers
it. Keep it deployed.

The web build talks to the online leaderboard functions in the same Firebase project; they are
built and deployed separately, see [Online leaderboard backend](#-online-leaderboard-backend).
Append `?leaderboard=off` to the URL to play without it (the CI boot check does that), or
`?leaderboard=http://127.0.0.1:5001/pistachio-rocksgit-75387-5c432/europe-west3` to use the
local emulators (only `localhost` and `127.0.0.1` addresses are accepted).

---

## 🪟 Windows

`.github/workflows/windows.yml` exports the **Windows Desktop** preset on `ubuntu-latest` to a
single `Pistachio.exe` (x86_64, game data embedded).

- Godot writes the icon (`godot/platform/windows/icon.ico`, rendered with the other app
  icons by `godot/tools/make_icons.gd`) and the version info into the exe. File and product version come from `GAME_VERSION`
  in `godot/scripts/consts.gd` (`0.4.0` becomes `0.4.0.0`).
- The job checks that the result is an x86-64 Windows executable with the expected
  version info, icon sizes and embedded game data, then uploads the **`pistachio-windows`**
  artifact: `Pistachio.exe`, `README.txt` and `licenses/` (Fredoka OFL, Godot Engine
  licence and third-party notices).
- On a `v*` tag it also runs the smoke test and attaches
  `Pistachio-windows-x86_64.zip` to the GitHub release for that tag. Bump
  `GAME_VERSION` before tagging; a mismatch only produces a warning.

No secrets are needed. The exe is not code-signed, so Windows SmartScreen warns on the
first start ("More info" → "Run anyway").

---

## 🐧 Linux and 🍎 macOS

`.github/workflows/desktop.yml` exports both on `ubuntu-latest`:

| Preset | Artifact | Release file | Contents |
| :-- | :-- | :-- | :-- |
| **Linux** | `pistachio-linux` | `Pistachio-linux-x86_64.tar.gz` | `Pistachio.x86_64` (game data embedded), `README.txt`, `licenses/` |
| **macOS** | `pistachio-macos` | `Pistachio-macos.zip` | `Pistachio.app` (universal: Apple silicon and Intel), `README.txt`, `licenses/` |

- The Linux job checks that the file is an x86-64 ELF executable and starts it headless for
  300 frames; any script error fails the build.
- The macOS job stamps `GAME_VERSION` into the bundle's version, then checks the bundle, the
  universal binary, the execute bit and `Info.plist`. The zip is re-packed with `zip -y` so
  the framework symlinks survive.
- On a `v*` tag both are attached to the GitHub release.

The macOS app is only signed ad hoc (no Apple Developer ID, no notarization), so Gatekeeper
blocks the first start: open it, then **System Settings → Privacy & Security → Open
Anyway**. The README in the zip says so. With a paid Apple account, Developer ID signing
and notarization can be switched on in the **macOS** preset (`codesign/*`,
`notarization/*`); the certificate and an App Store Connect API key would then need to be
secrets.

On Linux, unpack and run `./Pistachio.x86_64` (it needs a desktop with OpenGL 3.3 or Vulkan).

---

## 🤖 Android

### Debug APK for testers (`android.yml`)

Every push to `main`, every pull request that touches `godot/` or `.github/actions/`, and
manual runs export the **Android** preset (a Gradle build, target SDK 36) as a debug APK for
arm64-v8a and armeabi-v7a devices running Android 7.0 (API 24) or later: phones, tablets,
Android TV and Fire TV. Download the `pistachio-android-debug` artifact from the run, unzip
it and install `Pistachio.apk` (allow "Install unknown apps", or `adb install -r
Pistachio.apk`; on a TV see [Fire TV](#-fire-tv-and-android-tv)).

Each build's version code is the workflow run number and its version name is
`<GAME_VERSION>-dev.<run>+<commit>`. Without the optional secret below, every build is signed
with a new throwaway key, so uninstall the previous debug build first (this deletes local
saves). To let testers update in place, create a debug keystore once and store it as a secret:

```bash
keytool -genkeypair -keystore pistachio-debug.keystore -storetype PKCS12 \
  -alias androiddebugkey -storepass android -keyalg RSA -keysize 2048 \
  -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
base64 -w0 pistachio-debug.keystore | gh secret set ANDROID_DEBUG_KEYSTORE_BASE64
```

### Google Play releases (`android-release.yml`)

Pushing a tag `vX.Y.Z`, or running the workflow by hand (Actions → Android release → Run
workflow, choosing the track and status), does the following:

1. Runs the smoke test.
2. Exports a signed **AAB** (preset **Android Play Store**: Gradle build, target SDK 36,
   min SDK 24) and a signed universal **APK** for sideloading (preset **Android**), and
   uploads both as the `pistachio-android-aab` and `pistachio-android-apk` artifacts. Both
   carry the [TV entries](#-fire-tv-and-android-tv), which the job checks.
3. On tags, attaches the APK as `Pistachio-android.apk` to the GitHub release for that tag
   (the download on pistachio.rocks). The AAB is only for Google Play.
4. Uploads the AAB to Google Play for `rocks.pistachio.game`. Tag pushes go to the
   **internal** track as a **draft**; manual runs use the track and status you choose.

Since 31 August 2026 Google Play requires new apps and app updates to target Android 16
(API 36); the Play Store preset targets API 36. Godot 4.7's 64-bit native
libraries are 16 KB page aligned, as Play requires for apps targeting Android 15+.

The version name is the tag without the `v` (manual runs use `GAME_VERSION` from
`godot/scripts/consts.gd`). The version code is the workflow run number + 100, so it goes up
with every run. Releases fail if the signing secrets are missing. Without the Play secret, the
upload is skipped (with a notice) and the AAB is still built.

The sideload APK is signed with the upload key, not Google's app signing key. Android
therefore treats it as a different app from the Play Store version (and from the Amazon
Appstore version, which Amazon signs): uninstall one before installing the other, which
deletes the local saves.

#### One-time setup

1. **Create an upload keystore** (once, and keep it plus the password in a password manager;
   never commit it):
   ```bash
   keytool -genkeypair -v -keystore pistachio-upload.keystore -storetype PKCS12 \
     -alias upload -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Pistachio"
   ```
   keytool asks for a password. A PKCS12 keystore uses the same password for the store and
   the key, and Godot only accepts one password.
2. **Add the GitHub secrets:**
   ```bash
   base64 -w0 pistachio-upload.keystore | gh secret set ANDROID_KEYSTORE_BASE64
   # macOS: base64 -i pistachio-upload.keystore | gh secret set ANDROID_KEYSTORE_BASE64
   gh secret set ANDROID_KEYSTORE_PASSWORD      # paste the keystore password
   gh secret set ANDROID_KEY_ALIAS --body upload
   ```
3. **Create a [Play Console](https://play.google.com/console/signup) developer account**
   (one-off fee of 25 USD, identity check with an ID document). For a **personal** account
   created after November 2023, Google requires a **closed test with at least 12 testers who
   stay opted in for 14 days in a row** before production access can be requested
   (Test and release → Production → Apply for production). Organisation accounts (with a
   D-U-N-S number) skip that. Google is also rolling out **developer verification**: register
   the package name `rocks.pistachio.game` and the SHA-256 of the signing certificate when
   Play Console asks; apps from Play Console accounts are registered there.
4. **Create the app in [Play Console](https://play.google.com/console)**: Create app → name
   "Pistachio", type Game, free. Work through the "Set up your app" tasks (privacy policy, app
   access, ads, content rating, target audience, data safety, store listing). For data safety:
   runs posted to the world leaderboard send the chosen name and the game stats of the run
   (no account, no device ID); posting is optional and can be switched off on the name entry.
   Store listing graphics: run `godot/tools/make_store_art.gd` (see
   [Store art](#store-art)) for the 512 px icon, the 1024 × 500 feature graphic and TV
   screenshots; phone screenshots can be taken on a phone.
5. **Make the first upload by hand.** The Play API cannot create an app's first release.
   Run *Android release* manually once before adding the Play secret, download the
   `pistachio-android-aab` artifact, then in Play Console go to Test and release → Testing →
   Internal testing → Create new release and upload `Pistachio-<version>.aab`.
   When Play Console asks, enrol in **Play App Signing** with a Google-generated app
   signing key. Your keystore becomes the *upload key*; Google signs what users install.
   ⚠️ This first upload fixes the package name `rocks.pistachio.game` for good: it can never
   be changed afterwards.
6. **Create a service account for uploads:**
   1. In [Google Cloud Console](https://console.cloud.google.com/), pick or create a project
      and enable the **Google Play Android Developer API**.
   2. Go to IAM & Admin → Service accounts → Create service account (for example
      `github-play-upload`, no project roles needed), then Keys → Add key → JSON, and
      download the file.
   3. In Play Console, go to Users and permissions → Invite new users, enter the service
      account's e-mail, add the Pistachio app and grant **Release apps to testing tracks**.
      Add **Release to production, exclude devices, and use Play App Signing** if CI should
      publish to production.
   4. Store the key, then delete the local copy:
      ```bash
      gh secret set GOOGLE_PLAY_SERVICE_ACCOUNT_JSON < service-account.json
      ```

7. **Android TV:** in Play Console go to Test and release → Advanced settings → Form factors,
   add **Android TV** and opt in. The TV listing needs the TV banner (1280 × 720,
   `tv_banner_1280x720.png`) and at least one TV screenshot (1920 × 1080); Google then reviews
   the app against its TV quality guidelines (remote navigation, no touch needed, Back
   works), which the TV mode meets.

After a tag push the release appears as a **draft on the internal track**. Review it in Play
Console and roll it out, or promote it to other tracks. `draft` is the only status Google Play
accepts until the app has been published. After that, a manual run with status `completed`
rolls a release out directly. The way to production for a new personal account: internal
test → closed test with 12+ testers for 14 days → apply for production → production
release.

---

## 📺 Fire TV and Android TV

The Android builds run on TVs and the game is played with the remote:

| Remote | In a run | In menus |
| :-- | :-- | :-- |
| Left / Right | move | move the focus |
| Up or Select (centre) | jump | Up moves the focus, Select confirms |
| Back | pause, again to resume | one screen back; on the start screen it closes the app |
| Menu or Play/Pause | pause and resume | – |

Gamepads paired with the TV work too (A jumps and confirms, B goes back). How it works:

- **TV mode** (`ScreenFit.tv`, detected through the Android features
  `android.software.leanback` and `amazon.hardware.fire_tv`, or forced with `-- --tv`)
  keeps menus and the HUD inside a 5 % safe area, hides the on-screen pause and full-screen
  buttons, focuses *Save* on the name entry and shows the remote's controls under How to
  Play.
- `project.godot` sets `application/config/quit_on_go_back=false`; `main.gd` handles Back
  (the go-back request and the Back key arrive in the same frame and count once).
- `godot/tests/tv_test.gd` plays the menus and a run with remote key presses at 1080p and
  720p and checks the safe area (CI runs it with the other tests).

**Manifest:** the editor plugin `godot/addons/android_tv/` adds, for Gradle builds, the
features touchscreen, faketouch, leanback and gamepad as *not required* (without that,
Play hides the app on TVs) and the TV banner (`godot/platform/android/tv_banner.png`,
320 × 180) as `android:banner`. *Show in Android TV* in both Android presets adds the
`LEANBACK_LAUNCHER` entry. `.github/actions/setup-android/check_tv.sh` checks every APK
for all of it.

### Store art

```bash
xvfb-run -a -s "-screen 0 2048x1280x24" godot --path godot --rendering-driver opengl3 \
  --fixed-fps 60 -s res://tools/make_store_art.gd
```

renders `godot/platform/android/tv_banner.png` (committed) and, into `builds/store/`:
`tv_banner_1280x720.png`, `feature_graphic_1024x500.png`, `icon_512.png`, `icon_114.png`,
`tv_background_1920x1080.png` and five 1920 × 1080 screenshots in TV mode.

### Sideloading on a Fire TV

1. Settings → My Fire TV → Developer options → **Install unknown apps** → allow
   *Downloader* (install the free *Downloader* app from the Appstore first). If Developer
   options are hidden: Settings → My Fire TV → About, press Select on the device name
   seven times.
2. In Downloader, enter `pistachio.rocks/apk` and install.

The same APK works on Android TV / Google TV (install it with a file manager or
`adb install`). Fire TV devices with **Vega OS** (for example the Fire TV Stick 4K Select
from 2025) cannot run Android apps at all, neither sideloaded nor from the Appstore.

### Amazon Appstore

1. Create a free account in the [Amazon Developer Console](https://developer.amazon.com/apps-and-games).
2. Add a new app (Android), category *Games → Arcade*.
3. Upload the signed APK from a release (`Pistachio-android.apk`; Amazon signs what it
   delivers with its own key). Under **Device support** keep the Fire TV models (and Fire
   tablets, if wanted); Amazon lists the matching devices from the manifest. Since August
   2025 the Amazon Appstore only serves Fire devices, not other Android phones.
4. Store listing: icons 512 × 512 and 114 × 114 (`icon_512.png`, `icon_114.png`), Fire TV
   app icon 1280 × 720 (`tv_banner_1280x720.png`), Fire TV background 1920 × 1080
   (`tv_background_1920x1080.png`), at least three screenshots (the TV screenshots, 1920 ×
   1080), a short and a long description, a privacy policy URL and the content rating
   questionnaire.
5. Submit. Amazon tests the Fire TV build against its criteria (remote navigation, Back,
   no touch required, safe area), which the TV mode is built for. Once it is live, add the
   store URL to `STORES` on the [downloads page](#downloads-page).

There is no Amazon upload in CI; each update is uploaded by hand in the Developer Console.

---

## 📱 iOS (optional)

`.github/workflows/ios.yml` builds the iOS app on a macOS runner (`macos-26`, Xcode 26) after
the smoke test. It runs when a `v*` tag is pushed and on demand: **Actions → iOS → Run
workflow** (tick **testflight** to upload the build). What it produces depends on the secrets
that are set:

| Secrets | Result | Artifacts |
| --- | --- | --- |
| none | Godot exports the Xcode project, which is built unsigned to prove it compiles | `pistachio-ios-xcode` (Xcode project), `pistachio-ios-unsigned` (unsigned `.ipa`) |
| signing | signed App Store build | `pistachio-ios-xcode`, `pistachio-ios` (`Pistachio.ipa`) |
| signing + App Store Connect API key | on tags or with **testflight** ticked, the `.ipa` is uploaded to TestFlight | as above |

The version is the tag (`v1.2.3` → `1.2.3`) or `GAME_VERSION` in `godot/scripts/consts.gd`;
the build number is `<run number>.<attempt>`.

**Without a paid Apple account** you can still play on your own iPhone: download
`pistachio-ios-xcode`, open `Pistachio.xcodeproj` in Xcode on a Mac, pick your personal team
under *Signing & Capabilities* (change the bundle ID if Xcode asks) and press Run. Apps signed
this way expire after 7 days.

### One-time Apple setup (signed builds and TestFlight)

1. **Apple Developer Program:** enroll at <https://developer.apple.com/programs/enroll/>
   (99 USD per year; an Apple Account with two-factor authentication).
2. **App ID:** [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list)
   → Identifiers → **+** → App IDs → App. Description `Pistachio`, explicit Bundle ID
   `rocks.pistachio.game`. No capabilities are needed.
3. **Distribution certificate (.p12):** Certificates → **+** → **Apple Distribution**.
   - On a Mac: Keychain Access → Certificate Assistant → *Request a Certificate From a
     Certificate Authority* (saved to disk), upload the `.certSigningRequest`, download
     the `.cer` and double-click it. In Keychain Access → *My Certificates*, right-click
     **Apple Distribution: … (TEAMID)** → Export → `distribution.p12` with a password.
   - Without a Mac:
     ```bash
     openssl genrsa -out distribution.key 2048
     openssl req -new -key distribution.key -out distribution.csr \
       -subj "/emailAddress=you@example.com/CN=Your Name/C=DE"
     # upload distribution.csr, download distribution.cer, then:
     openssl x509 -inform DER -in distribution.cer -out distribution.pem
     openssl pkcs12 -export -inkey distribution.key -in distribution.pem -out distribution.p12 \
       -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
     ```
4. **Provisioning profile:** Profiles → **+** → Distribution → **App Store Connect** →
   App ID `rocks.pistachio.game` → the Apple Distribution certificate → name it, e.g.
   `Pistachio App Store` → download the `.mobileprovision`.
5. **App record:** [App Store Connect](https://appstoreconnect.apple.com/apps) → Apps →
   **+** → New App: platform iOS, a name (must be unique on the App Store), primary
   language, Bundle ID `rocks.pistachio.game`, any SKU (e.g. `pistachio`). For testing,
   open the app's **TestFlight** tab and add yourself to an internal testing group.
6. **API key:** App Store Connect → Users and Access → Integrations →
   [App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api) →
   Team Keys → **+**, access **App Manager**. Download `AuthKey_<KEY ID>.p8` (only
   possible once) and note the **Key ID** and the **Issuer ID** shown above the list.
   (The Account Holder may first have to request API access there.)
7. **GitHub secrets:**

   | Secret | Value |
   | --- | --- |
   | `IOS_CERTIFICATE_P12_BASE64` | `base64 -i distribution.p12` (Linux: `base64 -w0 distribution.p12`) |
   | `IOS_CERTIFICATE_PASSWORD` | password of the `.p12` |
   | `IOS_PROVISIONING_PROFILE_BASE64` | `base64 -i Pistachio_App_Store.mobileprovision` |
   | `APP_STORE_CONNECT_KEY_ID` | Key ID, e.g. `AB12CD34EF` |
   | `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID (a UUID) |
   | `APP_STORE_CONNECT_API_KEY_BASE64` | `base64 -i AuthKey_<KEY ID>.p8` (the plain `.p8` text works too) |

   With the GitHub CLI: `base64 -i distribution.p12 | gh secret set IOS_CERTIFICATE_P12_BASE64`.
   The team ID is read from the provisioning profile.

The certificate and the profile expire after one year: create new ones and update the two
secrets. Before a public App Store release, App Store Connect also needs screenshots (iPhone
and iPad), a privacy policy URL, the age rating and the App Privacy answers (see the data
safety note under [Android](#-android): the world leaderboard stores the name and stats of
posted runs).

---

## 🏆 Online leaderboard backend

The online leaderboard runs on Cloud Functions for Firebase (2nd gen, Node.js 22) and Cloud
Firestore in the same Firebase project as the website. The code lives in [`functions/`](../functions/)
(TypeScript, `firebase-functions` v7, `firebase-admin`); [`firestore.rules`](../firestore.rules)
denies every client read and write, so only the functions (Admin SDK) touch the data.
[`firestore.indexes.json`](../firestore.indexes.json) holds the composite indexes, the TTL policy
for runs and the index exemptions for the array fields.

`.github/workflows/backend.yml`:

| Event | Jobs |
| :--- | :--- |
| Pull request or push touching `functions/`, `firestore.*`, `firebase.json`, `.firebaserc`, `godot/`, the `setup-godot` action or the workflow | lint (ESLint + type check), build, tests against the Firestore and Functions emulators, then the Godot client test ([`godot/tests/online_test.gd`](../godot/tests/online_test.gd)) against the same emulators |
| Push to `main` that changes a backend file (anything above except `godot/` and the action), manual run on `main` | the same, then `firebase deploy --only functions,firestore` |

Without the `FIREBASE_SERVICE_ACCOUNT` secret the deploy is skipped with a notice. Runs on `main`
are queued, never cancelled, so a started deploy always finishes.

The game reaches the functions through the `Leaderboard` autoload
([`godot/scripts/leaderboard.gd`](../godot/scripts/leaderboard.gd)): `start` when a run begins,
`submit` after the name entry (only if the player left "Show this run on the world leaderboard"
switched on) and `scores` for the World tab of the high scores. Tests and local builds point it
elsewhere with `--leaderboard-url=<url>` after `--` on the Godot command line or the environment
variable `PISTACHIO_LEADERBOARD_URL`; the value `off` turns it off.

### API

Three callable functions in `europe-west3`, all with CORS enabled for any origin, at most 10
instances, no Firebase Auth or App Check. They follow the
[callable protocol](https://firebase.google.com/docs/functions/callable-reference):
`POST https://europe-west3-pistachio-rocksgit-75387-5c432.cloudfunctions.net/<name>` with
`Content-Type: application/json` and the body `{"data": {...}}`. Success is HTTP 200
`{"result": ...}`, errors are `{"error": {"status": "...", "message": "..."}}`.

| Function | `data` | `result` |
| :-- | :-- | :-- |
| `start` | `{version, character_id}` | `{session_id}` |
| `submit` | `{session_id, name, score, year, month, month_reached, rocks_destroyed, drops_collected, revives, max_health, final_speed, acquired_skills: [id], achievements: [{id, level}], character_id, version, input?, field_width?, near_misses?, best_combo?, stomps?}` | `{rank, total, entry}` |
| `scores` | `{version, limit?}` (default 20, at most 50) | `{version, total, entries: [entry]}`, best score first, earlier entry first on equal scores |

An `entry` is `{id, name, score, year, month, month_reached, rocks_destroyed, drops_collected,
revives, max_health, final_speed, acquired_skills, achievements, character_id, version, input,
field_width, near_misses, best_combo, stomps, date}` with `date` as an ISO-8601 string. `input`
(`keyboard`, `gamepad` or `touch`: the controls used most) and `field_width` (the play field's width
in pixels, 800 for the classic window) are optional in `submit` and stored only when sent; an entry
without them has `""` and `0`. The same goes for `near_misses` (close calls: rocks that landed right
beside the nut), `best_combo` (the longest combo) and `stomps` (squirrels the nut landed on), which
the game sends since 0.6.0; an entry without them has `0`. `rank` is 1 + the number of entries of
the same version with a strictly higher score, `total` the number of entries of that version.

**Daily Challenge.** Each UTC day has its own board: the version
`<GAME_VERSION>-daily-<yyyymmdd>`, for example `0.6.0-daily-20261213`. The game plays the day's nut
and seed (`godot/scripts/daily.gd`), opens the run with that version and fetches the Daily tab
with it, so daily runs never mix with the normal list. `start` only opens a run on a daily board
from one day before to one day after its UTC day (clock slack) and answers `INVALID_ARGUMENT`
otherwise, also for a date that does not exist. `submit` and `scores` treat it like any other
version.

| Status | When |
| :-- | :-- |
| `INVALID_ARGUMENT` | wrong JSON type or missing field; `version`/`character_id` not matching `^[A-Za-z0-9._-]{1,32}$` (`start`, `scores`); a Daily Challenge board that is not open (`start`); `limit` not a positive integer; `version` differs from the run's. A malformed `submit` does not use up the run, a version mismatch does. |
| `NOT_FOUND` | unknown or expired run (runs expire 8 hours after `start`) |
| `FAILED_PRECONDITION` | the run was already submitted (accepted or rejected) |
| `PERMISSION_DENIED` | the result is not plausible (see below); the run is used up |
| `INTERNAL` | anything unexpected |

`submit` checks, with `months = year * 12 + month` and `elapsed` = server seconds since `start`:
`month` 0–11, `year` ≥ 0, `months` ≤ 1000, `month_reached` = `months` or `months + 1`,
`months * 30 ≤ elapsed + 60`, `rocks_destroyed ≤ 10 * seconds + 50` with
`seconds = months * 30 + 30`, `near_misses ≤ 3 * seconds`, `stomps ≤ 0.25 * seconds + 5`,
`best_combo ≤ near_misses + stomps + rocks_destroyed`,
`score ≤ seconds + rocks_destroyed * 200 + near_misses * 15 + stomps * 125 + 5000` (a combo
multiplies points by up to 5: 4 points for the biggest rock × 10 when golden × 5, 3 per close
call × 5, 25 per stomp × 5), all counts ≥ 0, `revives` ≤ 50,
`drops_collected` ≤ 100000, `max_health` and `final_speed` finite and 0–100000, at most 1100 skill
ids and 20 achievements (level 1–1000), skill and achievement ids matching
`^[A-Za-z0-9._-]{1,40}$`, `character_id` matching `^[A-Za-z0-9._-]{1,32}$`, `input` one of
`keyboard`, `gamepad` and `touch`, `field_width` an integer from 400 to 4000. The name is
NFC-normalised, control and format characters (zero-width, bidi overrides) are removed, whitespace
is collapsed and trimmed, and the result is cut to 20 code points; an empty name becomes
"Anonymous Nut". The constants are in [`functions/src/config.ts`](../functions/src/config.ts).

Collections: `runs` (one document per `start`: `created_at`, `expire_at`, `status` `pending` →
`used`; deleted by the TTL policy on `expire_at`, usually within a day of expiring) and
`leaderboard` (one document per accepted score). The collections `scores` and `sessions` of the
retired React version are not read any more.

### Local development and tests

```bash
cd functions
npm ci
npm run lint        # ESLint and a type check of the sources and tests
npm test            # builds, starts the Firestore and Functions emulators, runs test/*.test.mts
npm run emulators   # serves http://127.0.0.1:5001/pistachio-rocksgit-75387-5c432/europe-west3/<name>
```

The emulators need Java 21 or newer; the Firestore emulator is downloaded to
`~/.cache/firebase/emulators` on first use. The tests move a run's `created_at` back in time
through the Admin SDK to check the time limit; the functions have no test backdoor.

The Godot client test plays through the real menus against the emulators. It refuses to run
against the production URL:

```bash
cd functions
npx firebase emulators:exec --only functions,firestore \
  "godot --headless --path ../godot -s res://tests/online_test.gd -- \
   --leaderboard-url=http://127.0.0.1:5001/pistachio-rocksgit-75387-5c432/europe-west3"
```

### Deploying

CI runs, from `functions/` (so `npx` uses the Firebase CLI version from `package-lock.json`):

```bash
npx firebase-tools deploy --only functions,firestore --project pistachio-rocksgit-75387-5c432 --non-interactive --force
```

The `firestore` target deploys the rules, the indexes, the field overrides and the TTL policy.
`--force` confirms what a non-interactive deploy would otherwise refuse or skip: it deletes
Firestore indexes and field overrides that are not in `firestore.indexes.json` (on the first
deploy: the indexes of the old `scores` collection and any TTL policy set by hand in the console),
deletes functions of the `default` codebase that are no longer in `functions/src`, and sets up
the Artifact Registry cleanup policy for the function images if there is none (without `--force`
a non-interactive deploy fails at that point). The predeploy hooks in `firebase.json` lint and
build the functions first.

The functions `start`, `submit` and `scores` replace the 2nd gen functions of the same names that
the React version deployed to `europe-west3`; they are updated in place. New composite indexes
take a few minutes to build; until then `submit` and `scores` fail with `INTERNAL` (the function
log names the missing index).

**One-time cleanup of the old data** (optional, run by a project owner after `firebase login`):

```bash
npx firebase-tools firestore:delete scores --recursive --project pistachio-rocksgit-75387-5c432
npx firebase-tools firestore:delete sessions --recursive --project pistachio-rocksgit-75387-5c432
```

### Service account roles

The deploy uses the same `FIREBASE_SERVICE_ACCOUNT` key as the web deploy (written to a temporary
file for `GOOGLE_APPLICATION_CREDENTIALS` and deleted at the end of the job). In addition to the
Hosting roles above it needs:

| Role | Why |
| :-- | :-- |
| Cloud Functions Admin (`roles/cloudfunctions.admin`) | create, update and delete functions. When it creates a function the CLI makes it public (`allUsers` as Cloud Run invoker), which needs `run.services.setIamPolicy`, a permission of Cloud Functions Admin. Firebase lists Cloud Functions Admin + Service Account User as the roles for deploying functions ([Firebase IAM permissions](https://firebase.google.com/docs/projects/iam/permissions), [Cloud Run roles](https://cloud.google.com/iam/docs/roles-permissions/run)). |
| Service Account User (`roles/iam.serviceAccountUser`) on the runtime service account | 2nd gen functions run as the default compute service account `<project number>-compute@developer.gserviceaccount.com`; deploying needs `iam.serviceAccounts.actAs` on it, and on the Cloud Build service account if the project uses a custom one ([Cloud Functions IAM roles](https://cloud.google.com/functions/docs/reference/iam/roles)). The CLI also checks `actAs` on the App Engine default service account `<project>@appspot.gserviceaccount.com` if that account exists. |
| Cloud Datastore Index Admin (`roles/datastore.indexAdmin`) | composite indexes and field overrides; TTL policies need `datastore.indexes.update` and `datastore.indexes.list` ([TTL policies](https://firebase.google.com/docs/firestore/ttl), [Firestore IAM](https://firebase.google.com/docs/firestore/security/iam)) |
| Firebase Rules Admin (`roles/firebaserules.admin`) | create and release the Firestore rules ([Firebase predefined product roles](https://firebase.google.com/docs/projects/iam/roles-predefined-product)) |
| Service Usage Consumer (`roles/serviceusage.serviceUsageConsumer`) | the CLI checks that the Cloud Functions, Cloud Build, Artifact Registry, Cloud Run, Eventarc, Pub/Sub, Storage and Firestore APIs are enabled. They already are (the old functions were deployed from this project); enabling a missing API would need Service Usage Admin ([Service Usage access control](https://cloud.google.com/service-usage/docs/access-control)). |
| Artifact Registry Reader (`roles/artifactregistry.reader`), optional | lets the CLI read the cleanup policy of the `gcf-artifacts` repository. Creating a missing policy needs Artifact Registry Administrator ([update repository settings](https://cloud.google.com/artifact-registry/docs/repositories/update-repo-settings)); set it once by hand instead (below). Without these roles the deploy only prints a warning. |

```bash
P=pistachio-rocksgit-75387-5c432; SA=github-deploy@$P.iam.gserviceaccount.com
N=$(gcloud projects describe "$P" --format='value(projectNumber)')
for r in roles/cloudfunctions.admin roles/datastore.indexAdmin roles/firebaserules.admin \
    roles/serviceusage.serviceUsageConsumer roles/artifactregistry.reader; do
  gcloud projects add-iam-policy-binding "$P" --member "serviceAccount:$SA" --role "$r"
done
gcloud iam service-accounts add-iam-policy-binding "$N-compute@developer.gserviceaccount.com" \
  --project "$P" --member "serviceAccount:$SA" --role roles/iam.serviceAccountUser
# Only if the App Engine default service account exists (see gcloud iam service-accounts list):
gcloud iam service-accounts add-iam-policy-binding "$P@appspot.gserviceaccount.com" \
  --project "$P" --member "serviceAccount:$SA" --role roles/iam.serviceAccountUser
# Once, as a project owner: delete function images older than one day.
npx firebase-tools functions:artifacts:setpolicy --location europe-west3 --days 1 --project "$P"
```

`roles/iam.serviceAccountUser` can also be granted on the whole project (simpler, but then the
key can act as every service account of the project). Either way, whoever holds a key that can
deploy functions can run code as the runtime service account. Role changes can take a few
minutes to apply.
