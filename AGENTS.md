# AGENTS.md

Instructions for AI coding agents working on Tbaredge. Humans: see README.md.

## What this is
A macOS menu-bar utility for MacBook trackpads. Sliding one finger up or down along the **right edge** of the trackpad changes volume; along the **left edge**, brightness. Normal trackpad behaviour stays untouched and resource use stays near zero.
Target hardware: 13" MacBook Air M4 (Mac16,12), macOS 27, trackpad 121.9 × 74.1 mm.

## Roadmap
The full plan is in `docs/PLAN.md`. **Phases 0–4 are built.** Built: gesture engine, volume, brightness, trackpad haptics, cursor hold, typing pause, sleep/wake handling, menu-bar app with **no permissions**, glass panel, Settings window (General + Apps), welcome window, edge indicator, app icon, per-app profiles, Sparkle 2 updater, CI workflow, and signing/notarization/DMG+ZIP release pipeline (`docs/RELEASING.md`).

## Layout
- `Sources/CMultitouch`: C declarations and a `dlopen` loader for the private MultitouchSupport framework
- `Sources/TbaredgeCore/Input`: `MultitouchBridge`, which reads trackpad contacts passively
- `Sources/TbaredgeCore/Gestures`: `GestureEngine` (state machine), `EdgeZones`, `EdgeSlideRule`
- `Sources/TbaredgeCore/Actions`: `LevelSlider`, the `LevelControl` protocol, and `EdgeAction` / `EdgeAssignment` (what each edge controls)
- `Sources/TbaredgeCore/System`: `SystemVolume` (CoreAudio), `DisplayBrightness` (DisplayServices), `Haptics`
- `Sources/mt-probe`: prints raw contacts, used to tune the settings
- `Sources/edge-demo`: terminal demo of the real gestures
- `Sources/TbaredgeCore/EdgeController.swift`: connects the touch reader, engine, sliders and cursor freezer (no UI)
- `Sources/Tbaredge`: the menu-bar app. Build and sign it with `scripts/bundle.sh` (output `build/Tbaredge.app`); `swift run` can't test launch at login.
  - AppKit entry point (`TbaredgeApp.swift`, no SwiftUI `App`), so every surface can sit on real window glass
  - `StatusController` (menu-bar icon and glass panel), `PanelView`, `SettingsView` (+ `SettingsWindow`; General and Apps tabs), `AppsSettingsView` (per-app rules), `Updater` (Sparkle 2 wrapper), `Welcome`, `HUD` (edge indicator), `MenuBarSymbol`, `GlassHost` (`NSGlassEffectView` wrapper), `Glass` (button style, shared colours), `AppModel` (settings and state)
  - `FrontmostAppObserver` (the app in front, from NSWorkspace notifications), `AppRules` (`AppRule`, `RuleStore` in UserDefaults, app icons)
- `scripts/bundle.sh`: builds `build/Tbaredge.app`, embeds `Sparkle.framework`, signs inside-out
- `scripts/release.sh`: packages universal DMG + ZIP + optional notarization + Sparkle `appcast.xml` + `SHA256SUMS.txt`
- `.github/workflows/ci.yml` & `.github/workflows/release.yml`: macOS 26 CI and tag-driven GitHub Releases
- `docs/RELEASING.md`: signing, notarization, Sparkle key setup, and release instructions
- `Sources/haptic-probe`: fires trackpad actuations one by one to pick the click
- `scripts/make-icon.swift`: regenerates `Resources/AppIcon.icns`
- `Tests/TbaredgeCoreTests`: Swift Testing unit tests

## MUST rules
1. **Build and tests pass.** Run `swift build` and `swift test` before calling any change done, and report failures as they are. Any change to `GestureEngine`, `EdgeZones`, `EdgeSlideRule` or `LevelSlider` needs a test. Engine tests feed it synthetic `MTTouch` frames (see `GestureEngineTests.swift`).
2. **Resource budget.**
   - No timers, polling or busy loops. Everything runs from callbacks (MultitouchSupport, the event tap, notifications).
   - No memory allocation per touch frame in the touch-processing path (`MultitouchBridge` → `GestureEngine` → `LevelSlider`). Reuse buffers and use value types.
   - Idle CPU ≈ 0%, under 1% while sliding, memory around 20 MB.
   - Only write system values when they have actually changed (`minWriteDelta`).
3. **Private API isolation.** Load private Apple frameworks (MultitouchSupport, DisplayServices, OSD) only through `dlopen`/`dlsym`, inside a dedicated wrapper that checks every symbol and fails cleanly (`init?`/`throws`). Never link them in `Package.swift` or the Xcode project. Each one needs a fallback or a clear error message.
4. **Never break the normal trackpad.** Never seize the device or block touches, clicks, scrolling or gestures. The **only** allowed interference is holding the cursor in place while an edge slide is *active* (`CursorFreezer`), released as soon as the finger lifts. Never add features that need permissions (Accessibility, Input Monitoring) without asking the user: the app currently needs none.

## Decision log (do not change silently)
These values were tuned with the user on real hardware. Propose changes; don't make them on your own.

| Setting | Value | Why |
|---|---|---|
| Edge strip width | **4%** of trackpad width (≈4.9 mm), user-adjustable 2–25% | User narrowed it 8% → 6% → 4%; slides drift sideways ≤ 0.3 mm |
| Gesture | One finger, slide **up or down**, must *start* inside the strip | User's choice; fingers moving in from the middle and multi-finger gestures are ignored |
| Activation | ≥ 3 mm vertical, vertical ≥ 2× horizontal; cancelled if > 6 mm sideways first | Measured activation 0.05–0.11 s |
| Direction | Up = louder/brighter (y = 1 at the top) | Confirmed with mt-probe |
| Mapping | Full trackpad height = 0 → 100% | User's choice |
| Haptics | One click exactly at each **10%** mark | Clicks every 1/16 felt like too much |
| Palm limit | `zTotal` > **1.2** = palm | Edge fingertips peaked at 0.94; palms measured 1.24–1.86 |
| Volume at 0% | Mutes; sliding up unmutes | Matches the keyboard volume keys |
| Cursor during a slide | Put back at its starting point on every touch frame (`CursorFreezer.hold`); always on, no setting | Measured drift: hold 0 pt; `CGAssociateMouseAndMouseCursorPosition` up to 294 pt; event tap dropping `mouseMoved` (needed Accessibility) up to 93 pt. The user had the other two removed. |
| Visual design | Liquid Glass via `NSGlassEffectView` as the window surface of the panel and indicator (behind-window `NSVisualEffectView` before macOS 26); content on glass uses light fills, never glass on glass. Follows the system's light/dark mode. **No appearance setting.** Settings and Welcome are standard windows (solid by macOS design) | SwiftUI `.glassEffect` on an opaque menu-bar window looked solid to the user |
| Menu bar | Panel (design option B): on/off switch, a card per edge with the live level, Pause 1 hour, Settings…, summary line, Quit; plus a "Tbaredge x.y.z is available…" line while an update is waiting | Chosen from the design canvas; the update line was approved by the user later |
| Icon | White brackets on a **black** rounded tile (design C, black instead of blue); menu-bar symbol = brackets, dimmed when off or paused, with a small dot between them while an update is waiting | Chosen from the design canvas; the dot was approved by the user later |
| Edge indicator | macOS (Control Center) slider look on glass: thick rounded track filled from the bottom in the system's primary colour, icon inside the track, no numbers or ticks. Stays beside the screen edge matching the trackpad edge; fades after lift-off | User asked for a macOS design but kept it beside the edge |
| Haptics | Trackpad actuator via MultitouchSupport (`TrackpadActuator`), actuation **ID 8** with unknown3 = 2 (probe label `8b`, picked by the user; ID 6 felt too weak); fallback `NSHapticFeedbackManager` | `NSHapticFeedbackManager` gave no clicks in the app (they worked in edge-demo, which doesn't hold the cursor) |
| Settings | Edge width 2–10%, sensitivity 100/75/50%, haptics on/off with a click every 10/20/25%, typing pause 0–2 s, launch at login, Sparkle updates (automatic check + Check for Updates… when signed with an EdDSA key) | Chosen in Phases 2 & 4 |
| Per-app profiles | Per app (bundle ID), each edge is Volume, Brightness or Off; an editable "All other apps" default. Panel: a row for the app in front with its own switch (design option A). Settings: an Apps tab listing apps with a menu per edge and + / − (design option A). A change applies from the next slide | No new actions: scroll, zoom and media keys would need Accessibility |
| Release | Free, open source on GitHub (MIT); Developer ID + notarization + Sparkle; not the Mac App Store | Private APIs rule out the App Store |

## Hardware testing
Agents cannot touch the trackpad. For anything involving real touches, haptics, volume or brightness:
- Ask the user to run `swift run mt-probe` (raw contacts and verdicts; Ctrl-C prints a summary) or `swift run edge-demo [--edge N]`, then paste the output.
- Say exactly what to do (for example "slide up on the right edge 3 times, then type a line with palms resting") and what to look for in the output.
- `swift run edge-demo --read` is safe to run yourself: it only reads the current volume and brightness.
- Don't change the user's volume or brightness from your own commands.

## Code style
- Swift 6 with strict concurrency. Touch frames arrive on a MultitouchSupport background thread. Mark types that cross threads `Sendable`; use `@unchecked Sendable` only with a comment explaining why it's safe. Run AppKit/UI work on the main thread.
- In command-line tools, keep the main queue on the main thread with `RunLoop.main.run()` or `NSApplication.run()`, not `dispatchMain()`.
- Doc comments (`///`) on all public API. Thresholds are in millimetres or fractions, never pixels.
- Small, focused files, one concern per file, in the folders listed above.
- No third-party dependencies, except Sparkle in Phase 4.

## Git
Commit or push **only when the user explicitly asks**. Never rewrite history. `.build/` and recorded `*.csv` files are ignored and must not be committed.
