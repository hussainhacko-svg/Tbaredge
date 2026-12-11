# Tbaredge: Plan v2 (trackpad edges)

| Topic | Decision |
|---|---|
| Hardware | 13" MacBook Air M4 (Mac16,12), macOS 27; trackpad 121.9 × 74.1 mm |
| Gesture | One finger, sliding up or down inside the left or right edge strip |
| Actions | Right = volume, Left = brightness |
| Zone width | Adjustable 2–25% of width; default **4% ≈ 4.9 mm** (user narrowed it 8% → 6% → 4%) |
| Cursor | Frozen while an edge slide is active (CGEventTap, Accessibility) |
| Palm rejection | Ignore for ~0.5 s after a key press; ignore palm-sized contacts |
| Feel | Smooth changes, haptic click every 10%, on-screen volume/brightness indicator |
| Mapping | Full trackpad height (≈74 mm) = 0 → 100% |
| Haptics | One click at every 10% mark (≈7.4 mm apart); 1/16 felt like too much |
| Direction | Up = louder/brighter (probe: y = 1 at the top) |
| Probe tuning | Slides drift sideways ≤ 0.3 mm, so 4% is ample; palm threshold 1.2 (edge fingertips ≤ 0.89, palms 1.24–1.86) |
| Per-app profiles | Reassign edge actions, or disable Tbaredge in an app |
| Release | Free and open source on GitHub: Developer ID, notarized, Sparkle updates |

## Pipeline
MultitouchSupport (passive) + CGEventTap → GestureEngine (idle → candidate → active → ended)
→ ProfileResolver → ActionRouter → Volume (CoreAudio) / Brightness (DisplayServices) / Haptics / HUD

## Phases
0. **Probe**: `mt-probe` (done). Tune edge width and palm threshold on real use.
1. **MVP**: GestureEngine, volume and brightness, frozen cursor, haptics, menu-bar app (Xcode app target)
2. **Polish** (in progress): menu-bar panel (option B), Settings window, welcome window, edge indicator, black brackets icon, Liquid Glass following the system appearance. Design canvas: https://claude.ai/artifact/7YGiPR7vxhpUVATWzxQMsx
3. **Profiles**: frontmost-app observer; reassign or disable per app
4. **Release**: CI, signing, notarization, Sparkle, README demo

## Risks
Private APIs (MultitouchSupport, DisplayServices, the system on-screen indicator) can change in a macOS update. Each sits behind its own small wrapper with a symbol check and a fallback.
