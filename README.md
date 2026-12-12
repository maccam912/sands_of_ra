# Sands of Ra

[Download the latest Android APK](https://github.com/maccam912/sands_of_ra/releases/latest/download/SandsOfRa.apk) · [All builds and checksums](https://github.com/maccam912/sands_of_ra/releases)

A quiet, offline match-three game for long listening sessions. Sail from Giza to Philae and the Lotus Court. Chase a personal best or take all the moves you want. The game has no timers, lives, ads, purchases, accounts, analytics or network permission.

<p align="center">
  <img src="docs/screenshots/title.png" width="31%" alt="The river at sunset on the title screen">
  <img src="docs/screenshots/solar-flare.png" width="31%" alt="A ray and nova combine to clear three rows and three columns">
  <img src="docs/screenshots/philae.png" width="31%" alt="A six-color board at the moonlit temple">
</p>

## Play

Swipe between neighboring jewels, or tap two in succession. Complete every goal above the board. Invalid swaps cost nothing. If the board ever runs out of moves it redeals for free. Golden sand loses a layer when you clear a jewel on it or directly beside it.

| Match | Power | What it does |
| --- | --- | --- |
| Four across or down | Sun ray | Sweeps the row or column |
| T, L or cross | Nova | Clears a 3 × 3 area |
| 2 × 2 square | Falcon | Clears neighbors and flies to a target |
| At least five in a line | Prism | Clears the chosen color |

**Tap a power to fire it anywhere it sits.** Swipe it onto any adjacent jewel to fire from there. A tapped prism picks the most common color. A swiped prism picks its neighbor's color. Powers caught in blasts fire too.

Swipe two powers together for a different effect. A falcon can carry a nova across the board. Two rays cross, a nova widens the cross, and two prisms clear everything. The in-game guide covers all pairings.

The first ten boards introduce the rules. The journey then generates levels from their numbers, with 20 board shapes, four to six colors and seven kinds of goals. Every tenth board starts with a pair of powers. The difficulty settles into a rhythm of easier and more involved boards. Par is optional.

Progress on the current level saves after each move. Journey lets you replay completed levels without replacing that save. Undo can step back through the last 48 moves of the open board. The results screen can replay the longest cascade from that attempt at a slower speed. Watching a replay never changes your score.

Settings include four sound levels, vibration, automatic hints and reduced motion. There is no background music. Android 11 and newer receive a 120 Hz display request during play. Actual frame rates depend on the device and its power settings.

## Development

Open the project in Godot 4.7 with the GL Compatibility renderer, or run these commands from the project root.

```sh
godot --path .
python3 tools/run_tests.py
godot --headless --script tests/rules.gd -- --balance
```

The normal suite imports the project, boots the main scene, plays 360 simulated games and checks rules, audio, recovery and touch interactions. The longer survey plays 480 levels with each of three strategies. The optional graphical harness `godot --resolution 540x1100 --script tools/capture.gd` writes previews under `build/` with a disposable profile.

## Android releases

Every push to main runs [Android CI](.github/workflows/android.yml). It tests each new commit, builds the passing revisions with Godot 4.7.2, verifies APK identity and signature, and publishes a release for each. Build codes use the workflow run number times 4,096 plus the commit's zero-based position in the push. Each tag is `v0.1.<code>`. The highest released code becomes Latest even if jobs finish out of order. Pull requests run tests without signing.

The package is `dev.maccam912.sandsofra` for ARM64 and ARMv7. Install a newer signed APK over an older one to keep local saves. For a fork, configure your own signing identity using GitHub Actions secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. Keep a secure backup of your key outside the checkout.

## Credits

The [art prompts](docs/art.md) accompany the original ImageGen artwork. The [audio generator](tools/generate_audio.py) documents the ElevenLabs effects and local processing. The game ships with the finished assets. Building and playing need no generation keys.

[Cinzel](assets/fonts/Cinzel-OFL.txt) and [Barlow](assets/fonts/Barlow-OFL.txt) are distributed under the SIL Open Font License. Built with [Godot Engine](https://godotengine.org/license/).
