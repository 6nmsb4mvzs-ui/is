# IS Mod Menu — Idle Slayer automation for macOS

A native macOS app (Swift, no Python, no browser). Press **M** while Idle Slayer is in front and a mod menu opens on top of the game. Every cheat can run alone or together with the others.

## Install

**Downloads:**
- [Prebuilt app (Apple Silicon)](https://github.com/6nmsb4mvzs-ui/is/releases/latest/download/IS-Mod-Menu-macOS.zip): unzip, move *IS Mod Menu.app* to Applications, then right-click › Open.
- [Source zip](https://github.com/6nmsb4mvzs-ui/is/archive/refs/heads/main.zip): recommended. Builds on your Mac, so permissions carry over to future updates.

**Option A: double-click.** Download this repo (**Code › Download ZIP**), unzip it, and double-click **`Install.command`** (the macOS equivalent of a `.run` file).
If macOS says it can't verify the developer, open **System Settings › Privacy & Security** and click **Open Anyway**. On macOS 14 and older you can also right-click the file and choose **Open**.

**Option B: one line in Terminal**
```bash
curl -fsSL https://raw.githubusercontent.com/6nmsb4mvzs-ui/is/main/install.sh | bash
```

The installer:
- installs Apple's Command Line Tools if they're missing (one-time)
- builds the app
- signs it with a key created on your Mac, so macOS permissions carry over to future updates
- installs it to `/Applications` and launches it
- quits and removes the old "Idle Slayer Cheat" prototype, including its Dock icon

On first launch, allow **Accessibility** (to send keys and clicks) and **Screen Recording** (to see the game). Then click **Relaunch app** in Settings.
On macOS 15 and newer, macOS also asks now and then whether IS Mod Menu may "bypass the system private window picker". Click **Allow**; that is the same Screen Recording permission.

## Game setup
- Windowed, 16:9 (1280×720 is the reference size; other 16:9 sizes are scaled)
- English language, custom cursor off
- Keybinds: Jump = **↑**, Boost = **→**
- Settings: portal dialogue off, rounded bulk on, hide locked quest rewards on
- To claim minions you need the **Leadership Master** ascension upgrade. To finish bonus stages 2 and 3 you need **Protect**.

## Cheats
| Group | Cheat | What it does |
|---|---|---|
| Farm | Autofarm Coins | Stays in the current dimension and goes for coins over enemies (jumps for airborne coins, dashes constantly) |
| | Autofarm Slayer Points | Stays in the current dimension and goes for enemies over coins (shoots constantly, dashes constantly) |
| Quests | Temporary / Normal / Event | Reads the quest list, claims rewards, then works on the cheapest open quest: farms coins or kills, switches dimension through the portal for "kill X" quests, and farms until a bonus stage or chest hunt shows up for those quests. Re-reads the list regularly, so new quests get picked up. |
| Progress | Auto Ascend | Ascends when the Slayer Point gain reaches the threshold (25% by default; adjustable) |
| | Auto Minions | Claims minions, then starts idle ones, most effective first. Ones you can't afford are skipped. |
| | Auto Equipment | Buys the equipment with the best output for its cost |
| | Auto Upgrades | Buys every affordable upgrade in the Upgrades tab, cheapest first. Skips Vertical Magnet unless you turn that off. |
| | Auto Perm Craft | Crafts every permanent item you can afford |
| | Auto Ads | Collects silver boxes and clicks AFK-money, x2 and free bonus popups |
| Minigames | Auto Rage | Rages on Megahorde and Soul Bonus |
| | Chest Hunt / Bonus Stage / Boss Fight / Ascending Heights | Solvers ported from the Windows script |
| Grinds | Achievement Grinder | Boosts on cooldown and fires mid-air arrows nonstop, with session counters (boost achievements up to 10,000 "Superluminal", Bow Pro, enemies slain, random-box triggers) |
| | Event Reactor | Reads event banners: Horde/Megahorde → nonstop arrows, Frenzy → boost spam (for "Boosted Boost"), coin events → jumps |
| | Portal Cycle | Travels to the next dimension whenever the portal is ready ("Wraith": 100 portal passes; materials from every dimension) |
| | Lounge Auto-Spin | With the Slayer Machine or Roulette open, keeps pressing Spin until the chips run out |
| | Megahorde Crafts | On a Megahorde with Soul Bonus, crafts Rage Pill and Soul Bonus before raging |

For long grinds (the play-time achievements need 2, 7 and 14 days), Settings has **Keep Mac awake while running** (on by default; it also stops macOS from throttling the app in the background) and **Auto-pause after N hours**.

How it behaves:
- Tasks that only press keys keep running while the menu is open or the game is in the background.
- Tasks that click (menus, shop) pause while the menu covers the game or another app is in front.
- Quest cheats may switch dimensions. Farm cheats never do.
- For "kill X" quests it learns which dimension each enemy lives in by watching quest progress, and remembers it. Settings has a button to reset what it learned.

## Calibration
Settings › Diagnostics:
- **Save snapshot** saves what the engine sees on the current screen: a picture, every pixel check (expected vs actual colour) and all readable text.
- **Calibration tour** hides the menu, opens every screen the cheats use (shop tabs, quests, ascension, minions, crafting, portal list), and saves a snapshot of each to `Desktop/ISMod Tour`. It takes about a minute; don't touch the mouse. It only opens and closes screens: it never buys, crafts, ascends or claims.

From Terminal, with cheats paused: `open -n -g -W "/Applications/IS Mod Menu.app" --args --tour ~/Desktop/ISMod\ Tour`

## Updates
Settings › Updates checks this repo's `VERSION` file. If a newer version exists, an **Update** button appears. It downloads the source, rebuilds it, replaces the app, quits the old copy and opens the new one.

You can also update from Terminal: `open -a "IS Mod Menu" --args --update`.

**Publishing an update:** push your changes, then raise the first line of `VERSION`. Any lines after it are shown in the app as release notes.

## Files
```
Install.command      double-click installer (runs install.sh)
install.sh           build → icon → sign → install → clean old versions → launch
VERSION              version + release notes read by the in-app updater
Sources/ISMod/
  App.swift          app lifecycle, floating panel, M hotkey wiring
  MenuView.swift     SwiftUI menu in Idle Slayer style (Cheats · Log · Settings)
  PixelFont.swift    embedded Silkscreen pixel font (OFL, see THIRD_PARTY_NOTICES.md)
  Engine.swift       worker thread, scheduler, runner, safety guards
  Game.swift         window finding, coordinate mapping, keyboard/mouse
  Capture.swift      ScreenCaptureKit stream, pixel search, Vision OCR
  Quests.swift       quest OCR, claiming, routing, portal, dimension learning
  Progress.swift     ascend, minions, equipment, upgrades, crafting, ads, rage
  Minigames.swift    chest hunt, bonus stages, boss, ascending heights
  Store.swift        cheat list, settings, log
  Support.swift      updater, M key, permissions, icon
Tests/               macOS end-to-end test (stand-in game window) + self-update test, run by CI
```
Logs: `~/Library/Logs/ISMod.log` (or the Log tab). Builds happen on your Mac, and the repo contains no keys or secrets.

Based on [Idle_Slayer_Script](https://github.com/Devil4ngle/Idle_Slayer_Script) by Devil4ngle and Djahnz, which supplied the pixel coordinates and minigame timings. For personal use only.

Grind and minigame research: [Idle Slayer Wiki – Minigames](https://idleslayer.fandom.com/wiki/Minigames), [100% Achievement Guide](https://gameplay.tips/guides/11825-idle-slayer.html), [LevelWinner guide](https://www.levelwinner.com/idle-slayer-guide-tips-tricks-strategies/), YouTube: [Bonus Stage 3 Guide](https://www.youtube.com/watch?v=yWkSzOFxa0c), [Grapple Run guide](https://www.youtube.com/watch?v=nzeDylg_aOI), [F2P Slayer Lounge Guide](https://www.youtube.com/watch?v=oRrivHGDtR4).
