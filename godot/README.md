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

Only the pistachio is available at first. Each other nut has its own challenge,
and its card in the nut menu shows the progress. Progress counts across all runs
and is saved with the high scores. Old save files get their progress from the
stored high scores once.

| Nut | Shell | Speed | Water | Perk | Unlocked by |
| :-- | --: | --: | --: | :-- | :-- |
| Pistachio | 100 % | 100 % | 100 % | — | available from the start |
| Chestnut | 100 % | 100 % | 100 % | Spiky husk: −20 % rock damage | reaching month 4 |
| Walnut | 150 % | 87.5 % | 100 % | — | smashing 100 rocks in total |
| Hazelnut | 90 % | 100 % | 150 % | — | collecting 75 water drops in total |
| Almond | 80 % | 120 % | 100 % | — | reaching month 7 in one run |
| Peanut | 70 % | 100 % | 100 % | +1 extra life | being revived by a Phoenix Kernel |
| Acorn | 100 % | 90 % | 100 % | 15 % block chance | reaching month 10 |
| Coconut | 200 % | 80 % | 125 % | Bigger target | surviving a whole year (month 13) |

The percentages multiply the base values: 20 shell HP, a top speed of 160 and 2 HP
per water drop. Everything lives in `scripts/characters.gd`.

Pistachio, walnut and chestnut are the hand-drawn originals shared with the web
build. Almond, hazelnut, peanut, acorn and coconut were added for this build in the
same format, and the web version does not have them. Every nut consists of three SVGs with an identical canvas:
`<id>-seed.svg`, `<id>-shell-left.svg` and `<id>-shell-right.svg`. The halves are
drawn on top of the seed and swing open around the bottom centre. The art keeps
its aspect ratio; `width_scale` and `height_scale` only change the hitbox
(the coconut uses both).

### Skills scale with the nut

The stat skills add a percentage of the nut's **own base value** (`scripts/nut_stats.gd`).
The gap between strong and weak nuts therefore stays the same for the whole run:

| Skill | Bonus per pick | Pistachio | Walnut | Peanut |
| :-- | :-- | --: | --: | --: |
| Shell Fortification | +25 % of base shell HP | +5 | +7.5 | +3.5 |
| Increased Agility | +30 % of base top speed | +48 | +42 | +48 |
| Water Affinity | +50 % of base water healing | +1 | +1 | +1 |
| Photosynthesis | 5 % of max shell HP per second standing still | 1 HP/s | 1.5 HP/s | 0.7 HP/s |

Soothing Rains, Stone Shell, Phoenix Kernel and Golden Touch work as in the web
version. The level-up cards show the exact numbers for the nut you are playing.

## Layout

```
assets/        Character artwork (three SVGs per nut)
assets/icons/  UI and HUD icons as SVG (skills, achievements, seasons, events)
fonts/         Fredoka (SIL Open Font License, see fonts/OFL.txt)
theme/         main_theme.tres: the project-wide UI theme
scenes/        Scene files (game world, HUD and the UI screens)
scripts/       Gameplay logic
  consts.gd              Tuning values (mirrors ../constants.ts)
  characters.gd          Playable nuts: base values, perks, unlock challenges
  nut_stats.gd           Shell, speed and healing of a run, with skill bonuses
  unlocks.gd             Unlock requirement helpers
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

The smoke test loads the real main scene and walks every menu. It checks the
unlock rules, the save migration and the stat maths. It then lets a simple bot
play a run with each nut and plays through a year and a half of game time, so
that every season and weather event runs at least once. Invariants are
checked on every frame, and the process exits with a non-zero code if one fails.
Your local save file is restored afterwards. CI runs the test before exporting and
also fails on any `SCRIPT ERROR` in the log.

## Differences from the web build

- High scores are saved locally to `user://savegame.cfg`; there is no online
  leaderboard, so the game works entirely offline.
- Sound effects are synthesised into `AudioStreamWAV` buffers instead of using the
  Web Audio API. Each sound is rendered once, spread over the first frames.
- Five extra nuts (almond, hazelnut, peanut, acorn, coconut). The chestnut has a
  perk of its own, and nuts are unlocked by playing.
- Skills scale with the nut's base values instead of adding fixed amounts.
- A pause menu, auto-pause on focus loss, full screen toggle and complete
  keyboard / gamepad navigation in the menus.

Everything else follows the same formulas as the web version: achievements,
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
