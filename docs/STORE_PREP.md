# Getting Banners of Eldmoor onto Steam and the App Store

What is already done in the game, and what only you (Ollie) can do.

## Already in the game

- **Settings menu** (title screen and in-game menu): display mode, vsync,
  frame limit and map detail on desktop; music/effects/mute; UI size (automatic
  on phones) and an edge margin; scroll speed, wheel-zoom direction, "ask before
  ending a turn", and rebindable keys (E end turn, Esc menu, Home my castle,
  R realm, WASD/arrows scroll, +/- zoom). Saved to `user://settings.cfg`.
- **Achievements**: 17 of them (list in `scripts/platform/achievements.gd`).
  They work everywhere: on Steam they go to Steam; on web/iPhone/other desktop
  builds they are kept on the device and shown with an in-game banner. The
  title screen has an Achievements page.
- **Steam layer** (`scripts/platform/platform.gd`), off unless all of these
  hold: GodotSteam is installed, `eldmoor/steam/app_id` is set, it is a desktop
  build, and the game was not started with `--no-steam`. The web build and
  iPhone build never try to load Steam.
- **Steam Cloud saves** via Steam's Remote Storage API: every save is
  uploaded, and a newer cloud save is pulled down when the game starts.
- **Phones**: buttons stay clear of the notch, rounded corners and the home
  bar (native iOS and Safari on the web), and the UI grows so every button is
  at least 44 x 44 points, Apple's minimum. `tools/phone_check.sh` checks this
  on iPhone SE, iPhone 15, iPhone 15 Pro Max and iPad Air sizes; CI runs it on
  every push and uploads screenshots.
- **Builds**: `.github/workflows/desktop.yml` builds Windows, macOS
  (universal, ad-hoc signed) and Linux on every push and pull request. Push a
  tag like `v0.2.0` and the builds are attached to a GitHub Release.
- Save files now live in a fixed folder named `BannersOfEldmoor`
  (Windows `%APPDATA%\BannersOfEldmoor`, macOS `~/Library/Application Support/BannersOfEldmoor`,
  Linux `~/.local/share/BannersOfEldmoor`).

## What you need to do

### Decide once

- [ ] **Bundle ID.** The presets use `com.shufflingman.bannersofeldmoor`. If you
      want another (e.g. your studio name), change it in `export_presets.cfg`
      (macOS and iOS) *before* creating the App Store record; it can't change later.
- [ ] **Final game name** and a proper app icon (1024 x 1024, no transparency).
      `assets/icons/app_store_1024.png` is a placeholder made from `icon.png`.

### Steam

1. [ ] Join Steamworks (partner.steamgames.com): identity, tax and bank forms.
2. [ ] Pay the **Steam Direct fee, US$100 per game** (you get it back once the
       game earns US$1,000). You then get an **App ID**.
3. [ ] In GitHub, Settings > Secrets and variables > Actions > Variables, add
       `STEAM_APP_ID` = your App ID. CI then also produces Steam builds.
4. [ ] In Steamworks, App Admin > Stats & Achievements, add each achievement
       with exactly these API names, then **Publish**:
       `FIRST_BLOOD, STONE_WALLS, FORTRESS, HOLD_THE_LINE, KINGSLAYER,
       TEN_PROVINCES, FORTY_PROVINCES, WAR_CHEST, GREAT_HOST, TEN_YEARS,
       CROWNED, CROWNED_HARD, WIN_MEN, WIN_ELVES, WIN_DARKELVES, WIN_GOBLINS,
       WIN_BARBARIANS` (names and descriptions are in `achievements.gd`).
       Each needs a 64 x 64 icon, locked and unlocked.
5. [ ] App Admin > Steam Cloud: set a byte quota (1 MB is plenty) and 10
       files per user. Use the API setting, not Auto-Cloud.
6. [ ] Upload builds with SteamPipe (steamcmd or the ContentBuilder in the
       Steamworks SDK), one depot each for Windows, macOS and Linux, using the
       `BannersOfEldmoor-steam-*.zip` files from CI.
7. [ ] Store page: description, at least 5 screenshots, a trailer is strongly
       advised, capsule images (header 920 x 430, small 462 x 174, main
       1232 x 706, vertical 748 x 896, page background 1438 x 810, library
       assets 600 x 900 and 3840 x 1240, logo). Content survey and pricing.
       Store capsules and three key art paintings are in `art_src/store/`
       (see its README.txt for what is done and what Steam still needs).
8. [ ] Put the page up as "Coming Soon" at least 2 weeks before release (a Steam
       rule) and send the build and page for Valve's review (a few days each).
9. [ ] macOS on Steam: Mac players will see "unidentified developer" unless the
       build is signed and notarised, which needs the Apple account below and a
       Developer ID certificate.

### iPhone / iPad (App Store)

1. [ ] Join the **Apple Developer Program, US$99 a year**
       (developer.apple.com/programs). Note your 10-character **Team ID**.
2. [ ] Add `APPLE_TEAM_ID` as a GitHub Actions variable. CI then produces
       `BannersOfEldmoor-ios-xcode.zip`, a ready Xcode project.
3. [ ] You need **a Mac with Xcode** (current version) for the last step: open
       the Xcode project, pick your team for signing, run it on your iPhone,
       then Product > Archive > Distribute App to App Store Connect.
4. [ ] In App Store Connect, create the app with the same bundle ID. Fill in:
       privacy "nutrition label" (the game collects no data), age rating
       questionnaire, a privacy policy URL (a simple page saying no data is
       collected is fine), support URL, description and keywords.
5. [ ] Screenshots: iPhone 6.9" (1320 x 2868 or landscape 2868 x 1320) and
       iPad 13" (2064 x 2752 / 2752 x 2064). Our phone check renders landscape
       screens you can start from.
6. [ ] Test on real devices with TestFlight, then submit for App Review
       (usually 1 to 3 days).
7. [ ] Optional later: Game Center achievements and iCloud saves need an iOS
       plugin; the achievement list is ready to reuse.

### Before any release

- [ ] Play the whole game on each platform; check the Settings menu and an
      achievement unlock with Steam running.
- [ ] Bump `config/version` in `project.godot` and the version fields in
      `export_presets.cfg`, then tag the commit `vX.Y.Z`.

## Running things locally

```sh
# tests
godot --headless -s res://tests/sim.gd
godot --headless -s res://tests/platform_test.gd
tools/phone_check.sh godot build/phone_check      # needs xvfb-run

# Steam build on your own machine
tools/steam/install_godotsteam.sh                  # never commit addons/godotsteam
# set eldmoor/steam/app_id in project.godot (480 = Valve's test app "Spacewar")
# Steam must be running and you must own the app (or use 480)
```

The project is on Godot 4.8, so the script installs GodotSteam for Godot 4.4
and newer (Godot Asset Library asset 2445). This has not been tried with a
real Steam app id yet; check that the GodotSteam release supports 4.8 when
the Steam build is first switched on.
