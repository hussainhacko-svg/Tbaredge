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
3. **Profiles**: frontmost-app observer; reassign or disable per app
4. **Release**: CI, signing, notarization, Sparkle, README demo

## Risks
Private APIs (MultitouchSupport and its trackpad actuator, DisplayServices) can change in a macOS update. Each sits behind its own small wrapper with a symbol check and a fallback.
