# Dungeon Swipe — Godot 4 (Android / iOS)

Native rebuild of the web game in `../index.html`, on the `rebuild` branch. The web build on `main` stays the playtest build.

## Layout

| Path | What |
|---|---|
| `core/` | Game rules, no nodes. `game.gd` is a function-by-function port of the web script; `rng.gd` is the bit-exact seeded RNG; `profile.gd` is everything saved (gems, bag, gear, market) |
| `data/game_data.json` | All balance data. **Generated**: edit `index.html`, then `node tools/extract_data.mjs` |
| `ui/` | `main.gd` (battle screen + animation; implements the view interface in `core/null_view.gd`), `screens.gd` (menus), `tile_view.gd`, `bar.gd`, `ui_kit.gd` |
| `services/` | `audio`, `haptics`, `ads`, `billing`, `cloud` — each finds its mobile plugin at runtime and falls back to a stub, so the editor runs without plugins |
| `audio/` | Rendered from the web build's synthesizer: `node tools/render_audio.mjs` |
| `tests/` | Parity tests against golden vectors recorded from the web build (`node tools/golden.mjs`) |

## Run

```sh
godot --path godot                                  # play (desktop: arrows/WASD, Z undo, X smash, Space bolt, Esc pause)
godot --headless --path godot -s res://tests/run_tests.gd   # tests
godot --path godot -- --autotest --shots=/tmp/shots         # scripted session + screenshots (add --autoplay to play world 1 to the end)
godot --path godot -- --clicktest                           # real mouse clicks: nav tabs, enter dungeon, smash, swipes
```

Tests replay 56 recorded fights (every room of every world, plus gear/relic/upgrade loadouts) and 400 board
moves against the web build, turn by turn. After changing rules in `index.html`, regenerate with
`cd tools && npm install && node golden.mjs && node extract_data.mjs`, then port the change to `core/game.gd`
until the tests pass.

## Platform plugins (install before store builds)

Without these, debug builds simulate ads and purchases (nothing is charged), and release builds hide them.

| Feature | Android | iOS |
|---|---|---|
| Rewarded ads | [Poing Studios AdMob](https://github.com/poingstudios/godot-admob-plugin) | same plugin |
| Purchases | [GodotGooglePlayBilling](https://github.com/godot-sdk-integrations/godot-google-play-billing) | [godot-ios-plugins](https://github.com/godot-sdk-integrations/godot-ios-plugins) `inappstore` |
| Cloud save / leaderboard | [Godot Play Game Services](https://github.com/godot-sdk-integrations/godot-play-game-services) | `gamecenter` + `icloud` from godot-ios-plugins |
| Haptics | built in (`VIBRATE` permission is on in the preset) | built in |

Then set in **Project Settings → dungeon_swipe**: real AdMob rewarded unit IDs (the defaults are Google's test
units) and leaderboard IDs. Store product IDs are in `services/billing.gd` (`gems_30` … `gems_4000`,
`starter_pack`; consumable except `starter_pack`).

## Store builds

- **Android**: install the Android build template (Project → Install Android Build Template), set a release
  keystore in the Android preset (never commit it), export the `.aab`, upload to Play Console internal testing.
- **iOS**: set your Team ID in the iOS preset, export, open the Xcode project, archive, upload to TestFlight.
  AdMob needs `GADApplicationIdentifier` and `SKAdNetworkItems` in Info.plist (the plugin's export step adds
  them) and an App Tracking Transparency prompt if you personalise ads.
- Both stores need privacy declarations for ads and purchases, and AdMob needs a consent (UMP) flow for EU users.
