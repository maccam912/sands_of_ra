# Sands of Ra

[Download the latest Android APK](https://github.com/maccam912/sands_of_ra/releases/latest/download/SandsOfRa.apk) · [All builds and checksums](https://github.com/maccam912/sands_of_ra/releases)

A quiet, offline match-three game for audiobook listeners. Take as much time as you want on each move. Retries are free and unlimited. No music, lives, ads, purchases, accounts, analytics or network permission.

<p align="center">
  <img src="docs/screenshots/title.png" width="31%" alt="Sands of Ra title screen">
  <img src="docs/screenshots/solar-flare.png" width="31%" alt="A ray and nova combine to clear three rows and three columns">
  <img src="docs/screenshots/philae.png" width="31%" alt="A puzzle set against the Egyptian landscape">
</p>

## Play

Swipe or tap two neighboring jewels to match three in a line or form a square. Finish every goal before you run out of moves. A swap or power activation costs one move. Cascades, hints, invalid swaps and automatic redeals are free.

| Match | Power | Effect |
| --- | --- | --- |
| Four across or down | Sun ray | Sweeps that row or column |
| T, L or cross | Nova | Clears a 3 × 3 area |
| 2 × 2 square | Falcon | Clears neighbors and flies to a target |
| Five or more in a line | Prism | Clears one color |

**Tap a power to fire it in place or swipe it onto a neighbor.** Neither requires a match. A tapped prism clears the most common color. Swipe to choose one.

Blasts trigger other powers. Swipe two powers together for a combo. A falcon can carry a nova across the board. Two prisms clear everything. See **Guide** for all pairings.

Clear a jewel on or beside golden sand to remove a layer. Loose grains bounce between jewels and pile up on ledges. Watch for little streams pouring through gaps and puffs of dust when jewels land. The loose sand is decorative. **Reduce motion** quiets the scenery, hides flying grains and shortens animations. Settings also control vibration, hints and sound.

## Moves and Ra’s bounty

The ring at the bottom shows how many moves remain. Pause to see the exact one-, two- and three-star targets. Your last move plays out in full, including every cascade. If any goals remain, undo the move or retry the same deal. Returning to the title after a loss gives you a fresh attempt.

**On a win, leftover powers fire automatically.** Every spare move then sends a little sun from the counter into the board to trigger another blast. Each volley scores 20 points per distinct jewel hit and 30 per power fired. The game saves the whole reward before playback. Tap **See results** to skip the animation and keep the points.

The [results screen](docs/screenshots/bounty.png) shows the bonus breakdown. Replaying the best cascade shows your actual move and never awards the bonus twice.

## Journey and stars

Journey generates puzzles from their level numbers. Each cycle visits 30 silhouettes, including the Winged Scarab, Ankh and Crescent Moon. Seven goal types build in difficulty over 130 levels, with easier boards along the way. Every tenth level starts with two powers.

- Finish for one star and the next level. Earn three stars at par or better. The two-star cutoff is halfway between par and the move limit, rounded down.
- Replay previous levels without disturbing your current puzzle. Only improvements add stars.
- **Themes** unlock at 3, 8, 16, 28, 45 and 70 stars. You keep your stars. Pick a sky and effects or let **Voyage** cycle through seven landscapes.

Progress saves after every move. **Undo** goes back 48 moves on the open board. Watch your best cascade in slow motion from the results screen.

## Install and update

**Install the signed APK over the existing app** to keep local saves. Unfinished puzzles from the unlimited-move releases retain their layout, refills and replay. They get a one-time allowance of remaining moves so the upgrade cannot immediately end a run. Earlier stars and unlocked themes carry over.

Supports ARM64 and ARMv7. Android 11+ receives a 120 Hz request. Actual refresh rates depend on hardware and power settings.

## Development

Use Godot 4.7 with GL Compatibility. Run from the project root.

```sh
godot --path .
python3 tools/run_tests.py
godot --headless --script tests/rules.gd -- --balance
```

The standard suite boots the game and checks the rules, bonus, audio, saves and touch controls. The extended survey tested 3,360 attempts across four strategies and 480 levels. All 480 had a verified three-star solution. The mixed strategy, which picks a random legal move 60% of the time and otherwise takes a hint, won 93% on levels 1–30, 80% on 31–90 and 62% on 91–480. Within that last group, it won 93% on Gentle, 61% on Steady and 37% on Tricky. These are simulation results. Run `godot --headless --script tests/finale.gd -- --stress` to check bonus accounting over 5,000 layouts.

Fresh levels get a move budget based on their goals, progression and difficulty. The game checks legal routes on private copies before you see the board, leaving the actual refill stream intact. If two deals defeat the bounded search, a verified clear-30 puzzle keeps the silhouette playable. Difficulty stays fixed during play and on retries.

For screenshots, run `godot --resolution 540x960 --script tools/capture.gd` with a graphical display. It uses a disposable profile and writes previews under `build/`. To record the opening, a theme unlock and two later combos, run `godot --fixed-fps 60 --write-movie build/preview.avi --script tools/preview.gd` after creating the build directory. Append `-- --bounty` to record a nine-wave win on the Great Pyramid instead.

## Android releases

[Android CI](.github/workflows/android.yml) tests each new commit pushed to `main` and publishes a verified, signed APK for every passing revision using Godot 4.7.2. Build codes use the workflow run number times 4,096 plus the commit's zero-based position in the push. Tags follow `v0.1.<code>`. The highest published code becomes Latest even if builds finish out of order. Pull requests run tests without signing.

The package is `dev.maccam912.sandsofra`. Forks need their own signing key and GitHub Actions secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. Back up the key securely outside the checkout.

## Art and sound

The finished assets ship with the game. Builds and play require no generation keys.

- [ImageGen prompts](docs/art.md) and [source artwork](assets/art) cover the jewels, icon and painted scenery. Godot adds moving light, sand and particle effects.
- [Blender star renderer](tools/render_star.py) bakes 32 angles of the golden reward star into one sprite sheet.
- [Audio generator](tools/generate_audio.py) documents the ElevenLabs prompts and local processing. Regenerating missing recordings uses ElevenLabs credits.

[Cinzel](assets/fonts/Cinzel-OFL.txt) and [Barlow](assets/fonts/Barlow-OFL.txt) are distributed under the SIL Open Font License. Built with [Godot Engine](https://godotengine.org/license/).
