# App Store screenshots

Rankings in the screenshots come from `store/captures/dataset.json`, not Game Center. Player names are invented.

1. `uv run scripts/make_screenshot_data.py` writes the dataset.
2. Build with the `SCREENSHOTS` flag. No scheme sets it, so shipped builds have none of this code:

   ```sh
   xcodebuild build -project CrownPrix/CrownPrix.xcodeproj -scheme CrownPrix -configuration Release \
     -destination 'generic/platform=iOS Simulator' -derivedDataPath <dir> \
     'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) SCREENSHOTS' CODE_SIGNING_ALLOWED=NO
   ```

3. Install on the simulators, launch with `SIMCTL_CHILD_CP_DATASET=<absolute path>` and `SIMCTL_CHILD_CP_SCREEN=<screen>`, and save `simctl io <id> screenshot` output to `store/captures/raw/`.

   | Device | `CP_SCREEN` → file |
   |---|---|
   | Watch 46mm | `race-f` → `race`, `tracks`, `grid`, `result`, `garage` |
   | iPhone 18 Pro | `board:silverstone` → `board`, `championship`, `analysis:spa` → `analysis` |
   | iPhone Duo | same as iPhone, prefixed `duo-`, with `--display=3` |

   The Duo's inner display is black until the device is opened and rotated to portrait in Xcode's Device Hub. The hinge slider only reaches the device when dragged with the window in front.
   Boot the iPhone paired with the watch, or the watch shows the disconnected icon.
4. Put Apple's bezels (developer.apple.com/design/resources, not in this repo) in `store/bezels/`: `watch-46mm.png` (Series 11 46mm, Titanium Natural, Stone Gray band), `iphone-18-pro.png` (Silver), `iphone-duo-inner.png` (Star White, inner, open, portrait).
5. `uv run scripts/make_store_shots.py` composes `store/shots/`. The Apple Watch set (`store/shots/watch/`) is the plain captures, saved without an alpha channel: App Store Connect rejects the simulator PNGs as they are.
6. `ship.py shots` validates, `ship.py push --confirm` uploads.

## Clips

The Pro tab's looping clips and the App Store preview come from simulator recordings in `store/captures/clips/`.

1. With the same capture build on the 46mm watch, record `CP_SCREEN=drive:<track>` (the car drives itself; `suzuka`, `catalunya`, `zandvoort`, `sepang`, `imola`, 22 seconds) and `garage-demo` with `simctl io <id> recordVideo --codec=h264`. Save an iPhone screenshot of `analysis-clip:spa` as `analysis.png`.
2. `uv run scripts/make_clips.py` renders the Pro tab header from the game code (`scripts/render_clip.swift`, sharper than a watch recording) and writes the app's clips to `CrownPrix/CrownPrix/Resources/` and the previews to `store/previews/`.
3. `uv run scripts/make_clips.py banner` renders the App Store header and search results videos (`header-<locale>.mp4`, `searchResult-<locale>.mp4`). They are in the Asset Library and placed on every locale by hand with `asc localizations placements create --video-id`; Korean uses `ko`, the rest `en-US`. `store/state.json` has no `creative_assets` entry for them, so `ship.py push` leaves the videos in place.

The videos animate Apple's watch image and let the track run past its screen, which Apple's marketing guidelines advise against. We accepted the review risk; if they are rejected, go back to the images in `store/shots/`.

`CP_SCREEN=pro-locked` shows the Pro tab before purchase.
