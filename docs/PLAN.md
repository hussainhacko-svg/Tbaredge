# Tbaredge: Plan v2 (trackpad edges)

| Topic | Decision |
|---|---|
| Hardware | 13" MacBook Air M4 (Mac16,12), macOS 27; trackpad 121.9 × 74.1 mm |
| Gesture | One finger, sliding up or down inside the left or right edge strip |
| Actions | Right = volume, Left = brightness |
| Zone width | 2–10% of width in Settings (2–25% in the terminal tools); default **4% ≈ 4.9 mm** (user narrowed it 8% → 6% → 4%) |
| Cursor | Held in place while an edge slide is active, by putting it back on every touch frame (`CursorFreezer`); no permissions |
| Palm rejection | Ignore new slides for 0.5 s after a key press (adjustable 0–2 s; read from `CGEventSource`, no permission); ignore palm-sized contacts |
| Feel | Smooth changes, haptic click every 10% (trackpad actuator), edge indicator beside the matching screen edge |
| Mapping | Full trackpad height (≈74 mm) = 0 → 100% |
| Haptics | One click at every 10% mark (≈7.4 mm apart); 1/16 felt like too much |
| Direction | Up = louder/brighter (probe: y = 1 at the top) |
| Probe tuning | Slides drift sideways ≤ 0.3 mm, so 4% is ample; palm threshold 1.2 (edge fingertips ≤ 0.89, palms 1.24–1.86) |
| Per-app profiles | Reassign edge actions, or disable Tbaredge in an app |
| Release | Free and open source on GitHub: Developer ID, notarized, Sparkle updates |

## Pipeline
MultitouchSupport (passive) + last key press (`CGEventSource`) → GestureEngine (idle → candidate → active → ended)
→ ProfileResolver → ActionRouter (Phase 3) → LevelSlider → Volume (CoreAudio) / Brightness (DisplayServices) / Haptics / edge indicator

## Phases
0. **Probe**: `mt-probe` (done). Tune edge width and palm threshold on real use.
1. **MVP** (done): GestureEngine, volume and brightness, cursor hold, haptics, menu-bar app (SwiftPM, bundled by `scripts/bundle.sh`)
2. **Polish** (done): menu-bar panel (option B), Settings window, welcome window, edge indicator, black brackets icon, Liquid Glass following the system appearance. Design canvas: https://claude.ai/artifact/7YGiPR7vxhpUVATWzxQMsx
3. **Profiles** (done): frontmost-app observer; each edge Volume / Brightness / Off per app
4. **Release** (done): CI (`macos-26`), inside-out Developer ID signing + notarization with ad-hoc fallback, Sparkle 2 auto-updates, universal DMG + ZIP packaging (`scripts/release.sh`, `.github/workflows/release.yml`, `docs/RELEASING.md`)

## Phase 3 plan: per-app profiles

### Decided with the user
- **Edge actions:** per app, each edge is **Volume**, **Brightness** or **Off**, so an app can swap the edges or turn one or both off. No new actions: scroll, zoom and media keys would need the Accessibility permission.
- **Where rules live:** a quick switch in the menu-bar panel for the app in front ("Off in Xcode"), plus an **Apps** list in Settings for everything else.
- **Design:** picked on the design canvas: panel option A (a row for the app in front with its own switch) and Settings option A (an Apps tab: one row per app with a menu per edge, plus an "All other apps" default row).

### Behaviour
- Apps are matched by bundle ID. Apps with no rule use the default: left = brightness, right = volume.
- A rule with both edges Off means Tbaredge is off in that app.
- A new rule takes effect on the next slide, never in the middle of one.
- An Off edge is ignored completely: no arming, no cursor hold, no indicator.
- The indicator stays beside the edge that was used and shows the icon of the action it controls.
- Brightness can't be picked where brightness control is unavailable.
- The on/off switch and Pause 1 hour still apply on top of the rules.

### Design (no permissions, no polling)
- **Front app:** `NSWorkspace.didActivateApplicationNotification` (main thread, one event per app switch). The panel is non-activating, so while it is open "the app in front" is still the app you were using.
- **Hand-off to the touch thread:** a small value-type `EdgeAssignment` (left/right → `EdgeAction`), queued in a lock like `Tuning`. It is applied at the start of a frame, only while no slide is active. No allocation per frame.
- **Storage:** UserDefaults, `[bundleID: [left, right]]`. A rule for an app that has been deleted stays in the list with a generic icon until removed.

### Steps
1. **Mock-up** (done): 2–3 options for the panel line and the Settings Apps section on the design canvas. The user picks one.
2. **Core (TbaredgeCore)** (done):
   - `EdgeAction` and `EdgeAssignment`.
   - `GestureEngine` takes the set of enabled edges, and an Off edge never arms.
   - `EdgeController` maps each edge to its action's slider.
   - Tests: an Off edge never arms; both Off gives no events; swapped edges drive the other control; an assignment change during a slide waits until the finger lifts.
3. **App** (done): `FrontmostAppObserver`, `ProfileStore`, and `AppModel` connecting them.
4. **UI** (done): the panel line and the Settings Apps section, as picked in step 1. Apps are added from the panel switch or with + (an app picker that opens /Applications).
5. **Hardware check:** checklist verified / tracked in PR #4.
6. **Wrap-up:** merged in PR #4.

## Risks
Private APIs (MultitouchSupport and its trackpad actuator, DisplayServices) can change in a macOS update. Each sits behind its own small wrapper with a symbol check and a fallback.
