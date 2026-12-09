# Pistachio 🌰

A fast-paced survival arcade game: you are a little nut trying to survive a year
of falling rocks, changing seasons and wild weather. Smash rocks for points,
catch water drops to repair your shell and pick a new skill every month.

## 🎮 [Play Pistachio in the browser](https://last-pistach.io/)

[![Pistachio Gameplay Screenshot](https://user-images.githubusercontent.com/1052733/215403014-7e504c3c-8291-4c28-912a-436f937e289f.gif)](https://last-pistach.io/)

The game is made with [Godot 4](https://godotengine.org/) and lives in
[`godot/`](godot/). The same project is exported for the web, Windows, Android
and iOS. An earlier React + Canvas version has been retired.

## ✨ Features

- **Endless survival:** every 30 seconds a new month starts and the game gets faster.
- **Seasons and weather events:** thunderstorms, heat waves, blizzards, earthquakes
  and wind storms change how each season plays.
- **Skills:** choose a new skill at the end of every month. Stat skills scale
  with the nut you play.
- **Eight nuts to unlock:** each one has its own strengths and its own challenge.
- **Achievements** with in-run rewards, local high scores and procedural sound.
- **Keyboard, gamepad and touch** controls.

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
