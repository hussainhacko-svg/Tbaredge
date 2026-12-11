<p align="center"><img src="docs/images/icon.png" width="128" alt="Tbaredge app icon: white brackets on a black tile"></p>

<h1 align="center">Tbaredge</h1>

<p align="center">Volume and brightness on the edges of your MacBook trackpad.</p>

Slide one finger up or down along the **right edge** of the trackpad to change the volume, or along the **left edge** to change the brightness. Everything else on the trackpad works exactly as before: clicking, scrolling and gestures are never blocked. Tbaredge lives in the menu bar, needs **no permissions**, and uses close to no CPU while idle.

**Status:** All four phases are built (gestures, glass UI, per-app profiles, CI and release packaging). See the [plan](docs/PLAN.md).

<p align="center">
  <img src="docs/images/panel.png" width="376" alt="Menu-bar panel: on/off switch, a row for Safari with its own switch, edge cards showing volume 46% on the left and brightness 72% on the right, Pause 1 hour and Settings buttons">
  <img src="docs/images/panel-off-dark.png" width="376" alt="The same panel in dark mode with Tbaredge switched off in Xcode: both edge cards faded and marked Off">
</p>

## Features

- **Edge slides.** One finger, up or down, starting inside a thin strip along the side (4% of the trackpad width by default, about 5 mm). Up means louder or brighter. The full height of the trackpad covers 0 to 100%.
- **Leaves normal use alone.** A slide only counts if it starts in the strip and moves mostly up or down. Fingers dragged in from the middle, multi-finger gestures and resting palms are ignored, and edges pause for half a second after you type.
- **Cursor stays put.** While an edge slide is active, the pointer is held in place, then released the moment you lift your finger.
- **Haptic clicks.** The trackpad gives a light click at every 10% (or every 20 or 25%).
- **Edge indicator.** A Control Center style slider appears beside the matching side of the screen and fades out after you lift your finger.
- **Per-app profiles.** In each app, each edge can be Volume, Brightness or Off, so you can swap the edges or turn Tbaredge off where you don't want it. The panel has a one-tap switch for the app in front.
- **Volume at 0% mutes**, and sliding up unmutes, like the keyboard volume keys.
- **No permissions.** No Accessibility or Input Monitoring prompts. Tbaredge only reads trackpad contacts and never blocks them.

## A closer look

<p align="center">
  <img src="docs/images/indicator.png" width="200" alt="Edge indicator in light and dark mode: a tall rounded track filled from the bottom to 62%, with a speaker icon">
  <img src="docs/images/welcome.png" width="560" alt="Welcome window: a trackpad drawing with the left edge strip in orange for brightness and the right edge strip in blue for volume, and three tips">
</p>

<p align="center">
  <img src="docs/images/settings-apps.png" width="480" alt="Settings, Apps tab: All other apps use Brightness on the left and Volume on the right; Safari is swapped; TV and Music have the left edge off; Preview has the right edge off; Xcode has both off">
</p>

Pictures are rendered from the app's own SwiftUI views with sample settings. On screen, the panel and the indicator sit on Liquid Glass and follow your light or dark appearance.

## Requirements

- A Mac trackpad, built-in or Magic Trackpad (haptic clicks need a Force Touch trackpad). Tuned on a 13" MacBook Air M4.
- macOS 15 or later. Liquid Glass needs macOS 26; earlier versions get a blurred panel instead.
- Brightness control works on the built-in display.
- Xcode or the Swift 6 toolchain, to build it.

## Install

### Download
Download the latest `Tbaredge-*.dmg` from [GitHub Releases](https://github.com/hussainhacko-svg/Tbaredge/releases), open it, and drag **Tbaredge** to **Applications**. Signed releases check for updates automatically via Sparkle (or click **Check for Updates…** in Settings).

### Build from source

```sh
git clone https://github.com/hussainhacko-svg/Tbaredge.git
cd Tbaredge
scripts/bundle.sh            # builds and signs build/Tbaredge.app
open build/Tbaredge.app
```

`scripts/bundle.sh debug` makes a debug build. The script embeds `Sparkle.framework` and signs with your Developer ID or Apple Development identity if you have one (set `TBAREDGE_SIGN_IDENTITY` to choose, or `-` for ad-hoc). To package a release (DMG, ZIP, checksums, and optional notarization / Sparkle appcast), run `scripts/release.sh` — see [docs/RELEASING.md](docs/RELEASING.md).

## Using it

1. On first launch a welcome window shows the two edges. Click **Try it**.
2. Slide one finger up or down along the right edge for volume, or the left edge for brightness.
3. Click the brackets icon in the menu bar for the panel:
   - the main switch turns Tbaredge on or off everywhere;
   - the row for the app in front turns both edges off in that app, and on again (a custom rule for that app comes back);
   - the cards show what each edge does in this app and its live level;
   - **Pause 1 hour** stops the edges until the time shown.
4. **Settings…** has two tabs:

| Tab | Setting | Range |
|---|---|---|
| General | Edge width | 2–10% of the trackpad width (shown in mm) |
| General | Sensitivity | 100%, 75% or 50% change for one full-height slide |
| General | Haptic clicks | On or off; a click every 10, 20 or 25% |
| General | Ignore edges after typing | 0–2 s (default 0.5 s) |
| General | Launch at login | On or off |
| General | Updates | Automatic checks and **Check for Updates…** (Sparkle, in signed releases) |
| Apps | All other apps | What each edge does by default (Brightness left, Volume right) |
| Apps | One row per app | Volume, Brightness or Off for each edge; + adds apps from /Applications, − removes |

A new rule takes effect from your next slide, never in the middle of one.

## How it works

Tbaredge reads raw trackpad contacts passively through Apple's private MultitouchSupport framework, the same data the system uses, so nothing is intercepted. A small state machine (`GestureEngine`) watches for one finger that lands in an edge strip and then moves far enough up or down (at least 3 mm, and twice as much vertically as sideways). Volume goes through CoreAudio, brightness through the private DisplayServices framework, and haptics through the trackpad's own actuator.

Everything runs from callbacks: no timers and no polling. The touch path allocates no memory per frame, and the app only writes a new volume or brightness when the value actually changes. Expect about 0% CPU while idle, under 1% while sliding, and around 20 MB of memory.

Private frameworks are loaded at runtime with `dlopen`, each behind a wrapper that checks every symbol and fails cleanly. Because of them, Tbaredge can't be on the Mac App Store, and a macOS update could break a part of it.

## Developer tools

```sh
swift build && swift test                # build and run the unit tests
swift run mt-probe                       # live contacts and edge-slide verdicts
swift run mt-probe --edge 10             # wider edge strips (10% of the width)
swift run mt-probe --palm 1.0            # stricter palm threshold
swift run mt-probe --record touches.csv  # save contacts for replay tests
swift run edge-demo                      # the real gestures from the terminal
swift run edge-demo --edge 6             # wider strips (default 4%)
swift run edge-demo --read               # print current levels, change nothing
swift run haptic-probe                   # fire trackpad clicks one by one
swift scripts/make-icon.swift            # regenerate Resources/AppIcon.icns
```

With `mt-probe`, slide along both edges and type with your palms resting, then press Ctrl-C for the contact-size summary used to tune palm rejection. The terminal demo doesn't hold the cursor, pause while you type, or show the indicator; the app does. To follow the app's log: `log stream --predicate 'subsystem == "app.tbaredge.Tbaredge"'`.

## Project layout

- `Sources/CMultitouch`: C declarations and a `dlopen` loader for MultitouchSupport and its actuator
- `Sources/TbaredgeCore`: the passive touch reader (`MultitouchBridge`), `GestureEngine`, `LevelSlider`, `EdgeAssignment`, volume (CoreAudio), brightness (DisplayServices), haptics, and `EdgeController`, which ties them together
- `Sources/Tbaredge`: the menu-bar app: AppKit windows hosting SwiftUI views (panel, Settings, welcome, edge indicator) and the per-app rules
- `Sources/mt-probe`, `Sources/edge-demo`, `Sources/haptic-probe`: command-line tools
- `Tests/TbaredgeCoreTests`: unit tests (`swift test`)
- `docs/PLAN.md`: the plan and phases; `AGENTS.md`: notes for coding agents

## Roadmap

0. Probe: tune the edge width and palm rejection (done)
1. MVP: gestures, volume, brightness, cursor hold, haptics, menu-bar app (done)
2. Polish: glass panel, Settings, welcome window, edge indicator, icon (done)
3. Per-app profiles (done)
4. Release: CI, Developer ID signing, notarization, Sparkle updates, DMG + ZIP packaging (done)

## License

MIT. See [LICENSE](LICENSE).
