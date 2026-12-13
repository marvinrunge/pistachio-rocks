# Pistachio — Godot project

The Pistachio game, written in GDScript for [Godot 4](https://godotengine.org/).
It started as a port of an earlier React + Canvas browser version, which has since
been retired; this project is now the only version of the game.

## Running

Requires Godot **4.7.2** (standard build, no C#/.NET). CI uses the same version, set
in `.github/actions/setup-godot/action.yml`.

```bash
godot --path .          # from this folder
```

Or import `project.godot` from the Godot project manager and press <kbd>F5</kbd>.

## Controls

| Action | Keys | Gamepad |
| :----- | :--- | :------ |
| Move   | `A` / `D` or `←` / `→` | Left stick / D-pad |
| Jump   | `W`, `↑`, `Space` or `Enter` | Bottom face button, D-pad up |
| Ability | `S` or `↓` | Left face button, D-pad down |
| Pause / back | `Esc` or `P` | Start (pause), right face button (back in menus) |
| Mute   | `M` | |
| Full screen | `F` or `F11` | |

On touch screens, hold the left or right half of the screen to move, swipe up to
jump and swipe down for the nut's ability. A jump pressed shortly before landing is buffered.
The game pauses itself when the window loses focus; the pause menu can also end the
run early and still record the score.

Every menu works with the keyboard or a gamepad (arrow keys / D-pad to move the
focus, `Enter` / bottom face button to confirm).

On Fire TV and Android TV the game is played with the remote: Left / Right move, Up or
Select jumps, Down uses the ability, Back pauses and resumes a run and goes one screen back in menus (on the
start screen it closes the app), Menu or Play/Pause pauses. In TV mode menus and the HUD
keep inside a 5 % safe area and the on-screen pause and full-screen buttons are hidden.
Start with `-- --tv` to try TV mode on a computer. See
[Fire TV and Android TV](../docs/RELEASING.md#-fire-tv-and-android-tv).

## Playing for points

Since 0.6.0 a run is more than dodging:

- **Combos.** Every caught water drop or snowflake, every stomped squirrel and every
  Seismic Slam or Ground Pound that smashes rocks adds a step to the combo. At 5, 10,
  20 and 35 steps all points from rocks, slams and stomps count ×2, ×3, ×4 and ×5
  (survival time does not). Any damage ends the combo, but the rock that ends it still
  counts with the full multiplier: build the combo up, then cash it in on a big rock.
  The HUD shows the combo under the score, and the run summary the best one.
- **Abilities.** Every nut has an ability on Down (`scripts/abilities.gd`). It
  recharges after use, and the first chip in the HUD shows when it is ready.

  | Nut | Ability | Recharge | What it does |
  | :-- | :-- | --: | :-- |
  | Pistachio | Dash | 5 s | a burst of 560 px/s in the walking direction |
  | Chestnut | Spike Ball | 10 s | 1.5 s curled up: rocks and squirrels bounce off, it stands still |
  | Walnut | Ground Pound | 10 s | smashes the rocks above the 240 px around it (dives first in mid-air) |
  | Hazelnut | Water Magnet | 12 s | pulls drops within 320 px in for 4 s |
  | Almond | Double Jump | 3 s | a second jump in mid-air |
  | Peanut | Slow Motion | 15 s | everything but the nut at half speed for 3 s (the month clock runs on) |
  | Acorn | Cap Shield | 12 s | the next rock, bite or bolt within 5 s does no harm |
  | Coconut | Coconut Milk | 20 s | regrows a quarter of the shell |

  An ability that would do nothing (a second jump on the ground, a drink with a whole
  shell) is not used up.
- **Squirrels.** From month 2, outside event months, a squirrel digs out of the lawn
  every 12–20 s (8–14 s in autumn), always 300 px from the nut, or as far as a narrow
  field allows. A shaking mound warns of it for 0.9 s. It runs at the nut a little
  slower than the nut walks (112 px/s, +3 a month, at most 136) and gives up after 9 s.
  Landing on it (or curling up as a spike ball) scares it off for 25 points and a
  combo step; if it catches the nut, it bites for 3 HP (+10 % a month) and runs.
- **Aimed lightning.** In thunderstorms, besides the random bolts, a marker follows
  the nut for 1.6 s at most 240 px/s, stops for 0.7 s and then a bolt strikes where it
  stopped.
- **Odd weather.** From month 2, half of the months without an event bring odd weather
  (`scripts/mutators.gd`). The skill screen forecasts the next month, and the month
  opens with a weather report:
  - **Gold Rain:** every smashed rock is golden (×10 points);
  - **Low Gravity:** half gravity for the nut (jumps twice as high), rocks fall at 75 %;
  - **Hail:** 1.8× as many stones, 9–16 px and 35 % faster;
  - **Fog:** only the 150–260 px around the nut can be seen.
- **Daily Challenge.** The start screen offers the challenge of the day (UTC). Everyone
  plays the same nut, locked or not, with the same seed: the same odd weather,
  squirrels, aimed lightning and, on a field of the same width, the same rocks. It has
  its own world board for the day (the *Daily* tab of the high scores), and the device
  keeps the best score of the last 30 days.

Everything that decides a run comes from the run seed through separate random streams
(`scripts/seeds.gd`): rocks, drops, luck (block, Golden Touch), the plan (wind, skill
offers) and one stream per month for squirrels and aimed lightning, plus one for the
month's weather. Picking a skill that brings more water therefore does not move a
single rock. Only cosmetics stay random.

## Fair on every screen

The play field always fills the screen, so a wide monitor or a phone in landscape
shows a wider field than the classic 800 x 700 window, and a phone held upright a
narrower one (down to 380 px). A run is still equally hard everywhere:

- **Same warning time.** The sky is equally tall on every screen and the world is
  anchored at the top. Rocks appear at the top edge and fall the same 580 px (the
  speeds were balanced for a 520 px sky and are scaled so a rock takes just as long).
  Only the lawn below the ground changes: phones held sideways show less of it, a
  phone held upright more, never more sky. The HUD moves onto that ground, so the whole
  sky stays clear, and in the browser the start screen suggests turning the phone
  sideways (`scripts/ui/rotate_hint.gd`). The apps are locked to landscape.
- **Same view of the sky.** The HUD is compact. In landscape it is a status bar along
  the top plus the achievement badges on the lawn, where nothing falls; when a phone
  leaves too little lawn, the badges join the bar. The calendar is
  one season icon that fills up over the season's three months, with a pip per month
  and the year in a bubble (`scripts/ui/season_gauge.gd`). Each achievement is a round
  badge whose ring fills towards the next level, with the level in a bubble
  (`scripts/ui/achievement_badge.gd`).
- **Same density.** Spawn rates, caps included, are tuned for 800 px and multiplied by
  `width / 800` (`game.gd`, `spawn_rates`). Every 800 px of a wide field is exactly as
  busy as the classic window, and a narrower upright field gets its share per pixel.
  Lightning scales the same way.
- **Same Seismic Slam.** It smashes the rocks within 800 px around the nut (pushed
  back inside at a wall), shown by a ripple along the ground. On the classic field
  that is the whole screen.
- **Same simulation at any frame rate.** The game logic runs in fixed steps of 1/60 s
  (`_physics_process`) with physics interpolation for smooth motion on 120 and 144 Hz
  screens. Every random number that changes a run comes from the run's own
  `RandomNumberGenerator`; particles and other looks use the global one. With the same
  seed and inputs, a run is identical at 30, 60 or 144 fps, and a jump is always
  115 px high. A slow device falls behind in real time rather than playing differently.

What cannot be made equal is shown instead. A wider field gives a better view to the
sides, and touch, keyboard and gamepad play differently. Every run records the
controls used most (`input`: keyboard, gamepad or touch) and the field width
(`field_width`, rounded to 50 px). The high score lists show the controls as an icon,
and a run's details show both.

### Phones and small screens

`scripts/screen_fit.gd` (autoload `ScreenFit`) sizes the world and the UI for the
screen. Godot's `expand` stretch mode keeps a base size visible and adds the rest:

- The base is 600 x 700, so the classic window and wider screens look as before.
  Screens held upright get a narrower base, so that the lawn (from the grass tips
  down) takes at most a third of the screen: a phone held upright plays on a field
  about 380 to 470 px wide, drawn big. The narrowest field is 380 px, which the
  world leaderboard still takes (it rounds to 400).
- On small screens (the shorter side is under 600 density-independent pixels, so
  phones) the base is 600 x 640: the lawn below the ground is cut from 120 to 60 px and
  everything on the field is drawn about 10 % bigger. The sky is never cut.
- The HUD and the menus are scaled until one UI pixel is at least 0.85
  density-independent pixels on screen (at most 1.6 times), and shrunk again when a
  screen's content would not fit. Menus rearrange for small rooms: start buttons in
  two columns or one, stacked skill cards, a narrow high score table and a two column
  run summary.
- The HUD picks one of three layouts (`hud.gd`): the status bar at the top with the
  badges on the lawn; on phones held sideways the badges in the bar; on an upright
  screen everything on the lawn just below the ground line, in two narrower rows with
  the pause button in the second. Warnings and toasts wrap to fit a narrow field.

### Smooth in a phone's browser

In the web build on a phone, the cost is less the drawing itself than the number
of draw calls and the vertex buffers Godot builds for each polygon or circle in a
`_draw()` that runs every frame. So whatever moves every frame is drawn cheaply:

- Particles (`particle_field.gd`) are quads cut from one small white texture that
  the script paints at start: a dot, a rock shard and a leaf, tinted per particle.
  Quads from one texture batch into a single draw call, however many there are.
  `ParticleField.draw_dot()` draws circles and ellipses the same way for the stars,
  meteor heads and burning patches; flame tongues and meteor trails are primitives,
  which batch too.
- Blizzard snow, hundreds of flakes at a time, is a native `CPUParticles2D`
  emitter: simulated in C++ and drawn as one multimesh.
- Rocks, snowflakes and meteor trails are drawn once on a child node that turns or
  pulses through its transform. A rock redraws only when its lighting has turned a
  further 1/64 of a circle.

In a phone-sized browser window, a blizzard, autumn leaves or a meteor shower now
cost about as much as a plain spring day; before, they halved the frame rate.

### No stalls on a TV stick

A Fire TV stick runs GDScript roughly ten times slower than a computer, so work
that takes a few milliseconds on a computer stalls the game there for a visible
moment. Three things used to happen right when a month ended or started, or just
after the game opened, and now happen ahead of time:

- **The meadow** (`ground.gd`): thousands of grass blades, flowers and leaves
  baked into one mesh, 12–19 ms on a computer at TV width. Every look a run can
  show (spring, summer, the darker thunderstorm summer, autumn) is baked on worker
  threads as soon as the width is known and kept, so a new season only swaps the
  mesh. Storms, earthquakes and meteor showers leave the grass alone and keep
  their season's mesh.
- **The sounds** (`sfx.gd`): all 20 are synthesised at startup, 230 ms on a
  computer, on worker threads instead of one per frame on the main thread.
- **The skill cards** (`ui/level_up_screen.gd`): built once while the start
  screen shows and refilled each month, instead of built anew.

A web build without thread support still bakes and renders on the main thread:
the sounds one per frame after startup, each meadow when it is first needed (and
then kept). The smoke test checks that every meadow and sound is ready and that
events keep their season's meadow.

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

Pistachio, walnut and chestnut are the hand-drawn originals. Almond, hazelnut,
peanut, acorn and coconut were drawn later in the same format. Every nut consists
of three SVGs with an identical canvas:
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

Soothing Rains, Stone Shell, Phoenix Kernel and Golden Touch add fixed amounts.
The level-up cards show the exact numbers for the nut you are playing.

### Ability, hazard and trade-off cards

Since 0.6.0 more cards come up (`scripts/skills.gd`). Every month ends with three cards
drawn from one pool of all 18 cards. The offer follows the run seed, so the Daily
Challenge offers everyone the same cards.

**Rarities.** Every card is Common, Rare or Epic; the card names its rarity, and rare and
epic cards wear a border in its colour. Each slot first rolls a rarity, then one of the
cards of that rarity. A rarity with no card left (taken once, maxed or ruled out) passes
its share to the others. Every offer has at least one common card.

| Rarity | Chance per slot | Cards |
| :-- | :-- | :-- |
| Common | 70 % | Shell Fortification, Increased Agility, Soothing Rains, Water Affinity, Squirrel Bane, Lightning Sense |
| Rare | 25 % | Quick Wits, Ability Boost, Giant Shell, Tiny Nut, Stone Shell, Photosynthesis |
| Epic | 5 % | Guardian Orb, Rock Crusher, Boulder Season, Phoenix Kernel, Golden Touch, Overcharge |

**Season and year ends.** After the third month of a season (its event month) one card,
shown in the middle, is sure to be rare or better (rare five times in six, epic once).
After every twelfth month it is sure to be epic. The level-up screen says so under the
title.

How often a given card is offered:

| | Each common card | Each rare card | Each epic card |
| :-- | --: | --: | --: |
| Normal month | 36 % | 12 % | 2 % |
| End of a season | 25 % | 21 % | 4 % |
| End of a year | 25 % | 7 % | 18 % |

| Card | Rarity | Effect |
| :-- | :-- | :-- |
| Quick Wits | rare, stacks to −60 % | the ability recharges 15 % faster |
| Ability Boost | rare, 3 stacks | +30 % of the ability's main value: Dash distance, Spike Ball / Slow Motion / Cap Shield / Water Magnet time (and the magnet's range), Ground Pound reach, Double Jump height, Coconut Milk healing |
| Overcharge | epic, once | the ability holds two charges, which come back one at a time |
| Squirrel Bane | common, once | stomps score double, squirrels run 15 % slower |
| Lightning Sense | common, once | every bolt warns 0.3 s longer, aimed lightning too |
| Guardian Orb | epic, up to 3 orbs | an orb circles the nut once every 1.8 s (rolling along the ground below it) and smashes the first rock it touches (not meteors) for the rock's usual points, without damage; then it rests 4 s. More orbs spread out evenly. |

**Trade-offs** are marked on their card and are taken once a run. Giant Shell and Tiny Nut
are rare, Rock Crusher and Boulder Season epic.

| Card | Good | Bad |
| :-- | :-- | :-- |
| Giant Shell | +60 % of the nut's base shell HP | 25 % bigger, −10 % of its base top speed |
| Tiny Nut | 25 % smaller, easier to dodge | −35 % of its base shell HP |
| Rock Crusher | rocks smashed with the shell score double | and do double damage |
| Boulder Season | 40 % fewer rocks, each worth more | 50 % bigger, so they hit harder |

Giant Shell and Tiny Nut rule each other out.

## Layout

```
assets/        Character artwork (three SVGs per nut)
assets/icons/  UI and HUD icons as SVG (skills, achievements, seasons, events)
fonts/         Fredoka (SIL Open Font License, see fonts/OFL.txt)
theme/         main_theme.tres: the project-wide UI theme
platform/      Per-platform export files (icons, TV banner, web boot check, downloads page), not packed into the game
addons/        android_tv: export plugin that adds the TV entries to the Android manifest
scenes/        Scene files (game world, HUD and the UI screens)
scripts/       Gameplay logic
  consts.gd              Tuning values
  characters.gd          Playable nuts: base values, perks, unlock challenges
  nut_stats.gd           Shell, speed and healing of a run, with skill bonuses
  unlocks.gd             Unlock requirement helpers
  skills.gd              Level-up cards, rarities and offers
  achievements.gd        In-run achievements and their rewards
  game.gd                Run orchestration: spawning, collisions, seasons, events
  player.gd              Physics and character rendering
  element.gd             Falling rocks, water, snow and meteors
  orb.gd                 A Guardian Orb's glow and recharge ring
  background.gd          Sky, sun / moon, hills and clouds
  ground.gd              Soil layer and the grass and flower foreground
  weather_layer.gd       Lightning, warning columns and burning ground
  fountain_layer.gd      Healing fountains (Rain Dancer reward)
  particle_field.gd      Debris, dust, leaves, sparks and the blizzard snow emitter
  floating_text_layer.gd Damage, heal and score popups
  main.gd                Screen state machine
  hud.gd                 In-game HUD (status bar, season gauge, badges, upright dock)
  screen_fit.gd          World and UI size for the screen (autoload)
  sfx.gd                 Procedural sound synthesis (autoload)
  save_data.gd           Local settings and high scores (autoload)
  leaderboard.gd         World leaderboard client (autoload, see below)
  ui/                    Menu screens and shared UI helpers
tests/         Headless smoke, focus, TV and fairness tests and the online leaderboard test
tools/         make_icons.gd, make_splash.gd, make_store_art.gd and licenses.gd (not packed)
```

## Testing

```bash
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd
godot --headless --path . --fixed-fps 60 -s res://tests/features_test.gd
godot --headless --path . --fixed-fps 60 -s res://tests/focus_test.gd
godot --headless --path . --fixed-fps 60 -s res://tests/tv_test.gd
godot --headless --path . -s res://tests/fairness_test.gd
```

The smoke test loads the real main scene and walks every menu. It checks the
unlock rules, the save migration, the stat maths and that a charged Seismic Slam
goes off on landing. It then lets a simple bot
play a run with each nut, using the nut's ability on the way, and plays through a
year and a half of game time, so that every season and weather event runs at least once. Invariants are
checked on every frame, and the process exits with a non-zero code if one fails.
Your local save file is restored afterwards. CI runs the test on every change
(`.github/workflows/test.yml`) and also fails on any `SCRIPT ERROR` in the log.

The features test steps the simulation by hand and checks the mechanics of
*Playing for points* one at a time: drop combos and the combo steps, a squirrel's
distance, chase, bite and stomp, aimed lightning striking where its marker stopped,
each nut's ability and its recharge, the ability keys and the swipe down, odd weather
(only in quiet months, about half of them, fixed by the seed, and what each kind does),
the forecast and weather report, the Daily Challenge (seed, nut, board name, best of
the day, the start screen button) and that rocks do not depend on the water. It also
checks every new skill card and the rules for offering them.

The focus test opens every screen in a landscape and a wide window and on a phone
held sideways and upright. It focuses each control that keyboard and gamepad players
can reach and checks that its whole focus outline is visible. The theme draws the outline 3 px outside the control,
so scroll lists use `FocusScroll` (`scripts/ui/focus_scroll.gd`): it scrolls the focused
control into view with room for the outline, and the list content sits in a
`MarginContainer` with `FocusScroll.PADDING` on every side.

The TV test plays with remote key presses on a 1080p and a 720p TV: Select starts a run,
Left / Right / Up / Select move and jump, Down is the ability, Back, Menu and Play/Pause pause and resume (a
Back press counts once, though Android reports it twice), Back leaves every menu, and
menus and the HUD stay inside the safe area. It also checks that a second gamepad works.

The fairness test checks the points of *Fair on every screen* in the classic window,
16:9, 20:9, a tall window and on a phone held sideways and upright. It checks that:

- the sky is the same height in each and the field at least 380 px wide; only phones
  cut the lawn, and upright the lawn takes at most a third of the screen;
- each 800 px stretch gets as many rocks and drops per second as the classic window
  (quiet months, the late-game cap, events and Hail);
- a slam in the middle and at either wall smashes the same rocks;
- a squirrel comes out the same 300 px from the nut, or as far as a narrow field allows;
- the HUD is drawn bigger on phones, keeps to its strip at the top and the lawn,
  takes the badges into the bar on the phone held sideways, and moves below the
  ground line on upright screens;
- the turn-sideways note, if it shows during a run, sits below the HUD.

It then starts itself again with `--fixed-fps` 30, 60 and 144 and plays the same
seeded, scripted run of seven months, ability presses included. Every result has to
match to the bit, combos, charges and squirrels too.

## World leaderboard

`scripts/leaderboard.gd` talks to three Firebase callable functions (`start`,
`submit`, `scores`; source in [`../functions`](../functions)). Every run opens a
server session when it starts; on the game-over screen the player decides whether the
run is posted (the switch is remembered). The server only accepts a run with an
unused session and plausible numbers: the months survived must fit into the time since
the session started, and the score must fit the months and rocks. Without a connection
every call fails after 10 seconds and the game carries on with its local scores.

The high scores screen has a *This device*, a *World* and a *Daily* tab. The world list is
per game version (`GAME_VERSION`), like the local one. The Daily tab shows the board of
today's Daily Challenge, `<GAME_VERSION>-daily-<yyyymmdd>`, which the server opens on that
UTC day only. Runs also send their best combo and stomps, which the server
needs to check scores a combo multiplied (see
[the API](../docs/RELEASING.md#api)).

For tests the backend address can be changed: `-- --leaderboard-url=<url>` on the
command line, the environment variable `PISTACHIO_LEADERBOARD_URL`, or in the Web build
`?leaderboard=off` / `?leaderboard=http://127.0.0.1:<port>/...`. `off` disables all
network access (the smoke test does this). `tests/online_test.gd` runs against the
Firebase emulators:

```bash
cd functions && npm ci
npx firebase emulators:exec --only functions,firestore \
  "godot --headless --path ../godot -s res://tests/online_test.gd -- \
   --leaderboard-url=http://127.0.0.1:5001/pistachio-rocksgit-75387-5c432/europe-west3"
```

## Exporting

`export_presets.cfg` is committed, so *Project → Export…* already offers:

| Preset | Output |
| :----- | :----- |
| `Windows Desktop` | `../builds/windows/Pistachio.exe` (x86_64, PCK embedded, icon and version info) |
| `Linux` | `../builds/linux/Pistachio.x86_64` (x86_64, PCK embedded) |
| `macOS` | `../builds/macos/Pistachio.zip` (universal `.app`, signed ad hoc) |
| `Android` | `../builds/android/Pistachio.apk` (Gradle build, for testing and sideloading on phones, tablets and TVs) |
| `Web` | `../builds/web/index.html` (no thread support, PWA enabled) |
| `Android Play Store` | `../builds/android-play/Pistachio.aab` (Gradle build, target SDK 36) |
| `iOS` | Xcode project / `.ipa` (needs macOS and Xcode to build) |

Paths are relative to this folder, so exports end up in `builds/` at the repository
root (git-ignored). Install the matching export templates once via
*Editor → Manage Export Templates…*. Android exports additionally need the Android
SDK, Java 17 and a debug keystore configured in *Editor → Editor Settings → Export →
Android*; both Android presets also need *Project → Install Android Build Template…*
(they are Gradle builds, so the `android_tv` plugin can add the TV banner), and the Play
Store preset a release keystore.

Platform files that are not part of the game live in `platform/` (Windows icon, Android
launcher icons, iOS app icon, the web boot check and share image). Every folder there
has a `.gdignore`, so Godot neither imports them nor packs them into the game data;
the export presets still read the icons from there.

The app icon is the pistachio (`assets/pistachio-*.svg`) on a grey stone. `icon.svg`
(window icon, web favicon and PWA icons) and every icon in `platform/` are rendered by one
script, with the same SVG renderer the game uses. Run it again after changing the artwork:

```bash
godot --headless --path godot -s res://tools/make_icons.gd
```

The splash screen (`theme/splash.png`) shows the start screen's logo, the pistachio and the
PISTACHIO title, on the blue the start screen's sky begins with, so the game seems to
open out of it. The image is square and opaque with the logo across its middle, and
the boot splash fits it to the screen (stretch mode Keep) on the same colour
(`application/boot_splash/bg_color`). The web build shows it while it loads, with a
green progress bar (styled in the head include of the Web preset), and its PWA starts on
the same colour. Its import is set to skip: every export packs the boot splash image
as a plain file anyway, and a second copy from the import system would put two
entries with the same name into the Android APK, which the signer refuses. The title
needs a renderer, so the script runs with a display:

```bash
xvfb-run -a godot --path godot --rendering-driver opengl3 -s res://tools/make_splash.gd
```

CI builds every preset with GitHub Actions. The workflows, the required secrets and the
store setup are described in [`../docs/RELEASING.md`](../docs/RELEASING.md).
