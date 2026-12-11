# Tbaredge

Slide one finger up or down along the **right edge** of the MacBook trackpad to change volume, or the **left edge** to change brightness. Normal trackpad behaviour is untouched, and resource use stays near zero.

Status: **Phase 2 done**: a menu-bar app with a glass panel, Settings, an edge indicator and trackpad haptics. Next up: per-app profiles. See [docs/PLAN.md](docs/PLAN.md).

## Phase 0 probe

```sh
swift run mt-probe                      # live contacts + edge-slide verdicts
swift run mt-probe --edge 10            # wider edge strips (10% of width)
swift run mt-probe --palm 1.0           # stricter palm threshold
swift run mt-probe --record touches.csv # save contacts for replay tests
```

Slide along both edges, type normally with palms resting, then press Ctrl-C to see the contact-size summary used to tune palm rejection.

## Run the menu-bar app

```sh
scripts/bundle.sh            # builds and signs build/Tbaredge.app
open build/Tbaredge.app
```

Click the menu-bar brackets icon for a panel with live levels, Pause 1 hour and Settings: edge width, sensitivity, haptics, typing pause and launch at login. No permissions are needed. The cursor stays still while you slide. Regenerate the app icon with `swift scripts/make-icon.swift`.

## Try it from the terminal

```sh
swift run edge-demo          # right edge = volume, left edge = brightness
swift run edge-demo --edge 6 # wider edge strips (6% of width, default 4%)
swift run edge-demo --read   # print current levels, change nothing
```

The terminal demo doesn't hold the cursor still, pause while you type, or show the edge indicator. The menu-bar app does.

## Layout

- `Sources/CMultitouch`: C declarations and a `dlopen` loader for the private MultitouchSupport framework
- `Sources/TbaredgeCore`: passive touch reader (`MultitouchBridge`), `GestureEngine`, `LevelSlider`, volume (CoreAudio), brightness (DisplayServices), haptics
- `Sources/mt-probe`: Phase 0 command-line tool
- `Sources/edge-demo`: terminal demo of the real gestures
- `Sources/Tbaredge`: the menu-bar app (AppKit windows hosting SwiftUI views on Liquid Glass: panel, Settings, welcome, edge indicator); `scripts/bundle.sh` turns it into a signed `.app`
- `Sources/haptic-probe`: fires trackpad clicks one by one to pick the haptic
- `Tests/TbaredgeCoreTests`: unit tests (`swift test`)

Uses private Apple frameworks. Not eligible for the Mac App Store.

## License

MIT. See [LICENSE](LICENSE).
