# Pistachio — Godot 4 rework

A stand-alone [Godot 4](https://godotengine.org/) port of the Pistachio survival
arcade game that lives in the repository root. It reimplements the same gameplay in
GDScript instead of React + Canvas, and needs nothing from the web project.

## Running

Requires Godot **4.3** or newer (standard build, no C#/.NET).

```bash
godot --path .          # from this folder
```

Or import `project.godot` from the Godot project manager and press <kbd>F5</kbd>.

## Controls

| Action | Keys | Gamepad |
| :----- | :--- | :------ |
| Move   | `A` / `D` or `←` / `→` | Left stick / D-pad |
| Jump   | `W`, `↑` or `Space` | Bottom face button |
| Pause / back | `Esc` or `P` | Start |
| Mute   | `M` | |
| Full screen | `F` or `F11` | |

On touch screens, hold the left or right half of the screen to move and swipe up to
jump, just like the web version. A jump pressed shortly before landing is buffered.
The game pauses itself when the window loses focus; the pause menu can also end the
run early and still record the score.

Every menu works with the keyboard or a gamepad (arrow keys / D-pad to move the
focus, `Enter` / bottom face button to confirm).

## Characters

| Nut | Perk | Trade-off |
| :-- | :--- | :-------- |
| Pistachio | Balanced classic | — |
| Walnut | +10 shell HP | −20 speed |
| Chestnut | Dependable all-rounder | — |
| Almond | +30 speed | −4 shell HP |
| Hazelnut | +1 HP from every water drop | −2 shell HP |
| Peanut | Starts with an extra life | −6 shell HP |
| Acorn | 15 % chance to block a rock | −15 speed |

The numbers live in `scripts/characters.gd`. Pistachio, walnut and chestnut
are the hand-drawn originals shared with the web build. Almond, hazelnut, peanut and
acorn were added for this build in the same format, and the web version does not
have them. Every nut consists of three SVGs with an identical canvas:
`<id>-seed.svg`, `<id>-shell-left.svg` and `<id>-shell-right.svg`. The halves are
drawn on top of the seed and swing open around the bottom centre.

## Layout

```
assets/        Character artwork (three SVGs per nut)
assets/icons/  UI and HUD icons as SVG (skills, achievements, seasons, events)
fonts/         Fredoka (SIL Open Font License, see fonts/OFL.txt)
theme/         main_theme.tres: the project-wide UI theme
scenes/        Scene files (game world, HUD and the UI screens)
scripts/       Gameplay logic
  consts.gd              Tuning values (mirrors ../constants.ts)
  characters.gd          Playable nuts and their stat modifiers
  skills.gd              Level-up skill pools (mirrors ../game/skills.ts)
  achievements.gd        In-run achievements and their rewards
  game.gd                Run orchestration: spawning, collisions, seasons, events
  player.gd              Physics and character rendering
  element.gd             Falling rocks, water, snow and meteors
  background.gd          Sky, sun / moon, hills and clouds
  ground.gd              Soil layer and the grass and flower foreground
  weather_layer.gd       Lightning, warning columns and burning ground
  fountain_layer.gd      Healing fountains (Rain Dancer reward)
  particle_field.gd      Debris, dust, leaves, embers, snow and sparks
  floating_text_layer.gd Damage, heal and score popups
  main.gd                Screen state machine
  hud.gd                 In-game HUD
  sfx.gd                 Procedural sound synthesis (autoload)
  save_data.gd           Local settings and high scores (autoload)
  ui/                    Menu screens and shared UI helpers
tests/         Headless smoke test
```

## Testing

```bash
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd
```

The smoke test loads the real main scene. It walks every menu, lets a simple bot
play a run with each character, and then plays through a year and a half of game
time so that every season and weather event runs at least once. Invariants are
checked on every frame, and the process exits with a non-zero code if one fails.
Your local save file is restored afterwards. CI runs the test before exporting and
also fails on any `SCRIPT ERROR` in the log.

## Differences from the web build

- High scores are saved locally to `user://savegame.cfg`; there is no online
  leaderboard, so the game works entirely offline.
- Sound effects are synthesised into `AudioStreamWAV` buffers instead of using the
  Web Audio API. Each sound is rendered once, spread over the first frames.
- Four extra characters (almond, hazelnut, peanut, acorn).
- A pause menu, auto-pause on focus loss, full screen toggle and complete
  keyboard / gamepad navigation in the menus.

Everything else follows the same formulas as the web version: skills, achievements,
seasons, weather events and the difficulty curve.

## Exporting

`export_presets.cfg` is committed, so *Project → Export…* already offers:

| Preset | Output |
| :----- | :----- |
| `Windows Desktop` | `../builds/windows/Pistachio.exe` (x86_64, PCK embedded) |
| `Android` | `../builds/android/Pistachio.apk` |
| `Web` | `../builds/web/index.html` (no thread support, PWA enabled) |

Paths are relative to this folder, so exports end up in `builds/` at the repository
root (git-ignored). Install the matching export templates once via
*Editor → Manage Export Templates…*; Android exports additionally need the Android
SDK and a debug keystore configured in *Editor → Editor Settings → Export → Android*.

The same presets are exported on CI by `.github/workflows/godot-export.yml`, which
uploads the `.exe` and `.apk` as build artifacts and publishes the Web export to
GitHub Pages.
