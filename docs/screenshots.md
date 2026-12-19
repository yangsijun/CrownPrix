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

   The Duo's inner display is black until the device is opened and rotated to portrait in Xcode's Device Hub.
   Boot the iPhone paired with the watch, or the watch shows the disconnected icon.
4. Put Apple's bezels (developer.apple.com/design/resources, not in this repo) in `store/bezels/`: `watch-46mm.png` (Series 11 46mm, Titanium Natural, Stone Gray band), `iphone-18-pro.png` (Silver), `iphone-duo-inner.png` (Star White, inner, open, portrait).
5. `uv run scripts/make_store_shots.py` composes `store/shots/`. The Apple Watch set (`store/shots/watch/`) is the plain captures.
6. `ship.py shots` validates, `ship.py push --confirm` uploads.
