# Pistachio 🌰

A fast-paced survival arcade game: you are a little nut trying to survive a year
of falling rocks, changing seasons and wild weather. Smash rocks for points,
catch water drops to repair your shell and pick a new skill every month.

## 🎮 [Play Pistachio in the browser](https://pistachio.rocks/)

[![Pistachio Gameplay Screenshot](https://user-images.githubusercontent.com/1052733/215403014-7e504c3c-8291-4c28-912a-436f937e289f.gif)](https://pistachio.rocks/)

**[Downloads](https://pistachio.rocks/download/)** for Android phones and tablets,
Fire TV and Android TV (played with the remote), Windows, macOS and Linux.

The game is made with [Godot 4](https://godotengine.org/) and lives in
[`godot/`](godot/). The same project is exported for the web, Windows, macOS, Linux,
Android (including TVs) and iOS. An earlier React + Canvas version has been retired.

## ✨ Features

- **Endless survival:** every 30 seconds a new month starts and the game gets faster.
- **Seasons and weather events:** thunderstorms, heat waves, blizzards, earthquakes
  and wind storms change how each season plays.
- **Skills:** choose a new skill at the end of every month. Stat skills scale
  with the nut you play.
- **Eight nuts to unlock:** each one has its own strengths, its own challenge and its
  own ability on Down: dash, spike ball, ground pound, water magnet, double jump, slow
  motion, cap shield or coconut milk.
- **Combos:** catch drops and stomp the squirrels that chase you to build a combo worth
  up to ×5 points, then cash it in on a big rock.
- **Ability and trade-off cards:** recharge faster, boost your ability or hold two
  charges, or take a deal like a giant shell that makes you a bigger target.
- **Card rarities:** cards are Common, Rare or Epic, such as the Guardian Orb that
  circles your nut and smashes rocks. Every season ends on a rare card, every year on
  an epic one.
- **Odd weather:** Gold Rain, Low Gravity, Hail or Fog, forecast the month before.
- **Daily Challenge:** the same nut and run for everyone, with its own leaderboard for
  the day.
- **World leaderboard:** post your run and see how it ranks worldwide (optional; every
  score is also kept on your device).
- **Achievements** with in-run rewards and procedural sound.
- **Keyboard, gamepad, touch and TV remote** controls.
- **Fair on every screen:** the field fills any screen, but every 800 px of it is as busy
  as the classic window and the game runs the same at any frame rate. The leaderboard
  shows which controls each run used.

## 🛠️ Running locally

Install [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/)
(the standard build, not .NET), then:

```bash
git clone https://github.com/marvinrunge/pistachio-rocks.git
cd pistachio-rocks/godot
godot --path .
```

Or open `godot/project.godot` in the Godot project manager and press <kbd>F5</kbd>.
Controls, characters, the skill system, the project layout and the smoke test are
described in [`godot/README.md`](godot/README.md).

## 📦 Builds and releases

GitHub Actions builds every platform from the same Godot project:

| Platform | Workflow | Result |
| :-- | :-- | :-- |
| Web | [`web.yml`](.github/workflows/web.yml) | deployed to [pistachio.rocks](https://pistachio.rocks/) (Firebase Hosting) from `main` |
| Windows | [`windows.yml`](.github/workflows/windows.yml) | `Pistachio.exe` |
| Linux, macOS | [`desktop.yml`](.github/workflows/desktop.yml) | `Pistachio.x86_64`, `Pistachio.app` (universal) |
| Android | [`android.yml`](.github/workflows/android.yml) | debug APK for testers (phones, tablets, Android TV, Fire TV) |
| Google Play | [`android-release.yml`](.github/workflows/android-release.yml) | signed AAB uploaded to Google Play and signed APK for the downloads page on `v*` tags |
| iOS (optional) | [`ios.yml`](.github/workflows/ios.yml) | Xcode project, signed `.ipa` and TestFlight upload with an Apple Developer account |
| Online leaderboard | [`backend.yml`](.github/workflows/backend.yml) | Cloud Functions and Firestore config in [`functions/`](functions/), tested against the Firebase emulators and deployed from `main` |

The smoke, focus, TV and fairness tests ([`test.yml`](.github/workflows/test.yml)) run on every change. Pushing a tag
such as `v0.5.0` builds all platforms and attaches them to a GitHub release, which
[pistachio.rocks/download](https://pistachio.rocks/download/) links to. The required
secrets and the one-time store setup are described in [`docs/RELEASING.md`](docs/RELEASING.md).
