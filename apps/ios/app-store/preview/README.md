# App Store preview video

[`iphone.mp4`](iphone.mp4) is the iPhone app preview: 26.4 seconds, 886 × 1920, in the same style as the [screenshots](../APP_STORE.md#sets). It is one
strip of seven panels with cut-paper foods on the seams, panned to the music, and rendered with [HyperFrames](https://www.npmjs.com/package/hyperframes).
The iPad, Mac and iPhone Duo have no video.

| Time | Panel | What it shows |
|---|---|---|
| 0:00 | Every recipe | Scrolling the library |
| 0:03 | Save from anywhere | The Share sheet just after a save |
| 0:07 | Sync with Mealie | Both icons, and the library |
| 0:09 | Cook step by step | Turning a page, then starting a timer |
| 0:14 | Plan your week | Typing "Taco night" into Monday |
| 0:18 | Shop from one list | Checking off groceries |
| 0:21 | Just recipes | The icon, and the ones you can pick |

The library, cooking, planning and shopping panels are simulator recordings with their waiting cut down. The Share sheet and the Mealie library are
stills of the app's own views moved by the composition, and the web page behind the Share sheet is drawn.

**Music:** "Still Pickin'" by Kevin MacLeod, CC BY 4.0. Show the credit in [`music/CREDITS.md`](music/CREDITS.md) wherever the video is.

## Change it

[`build.mjs`](build.mjs) holds the words, colors, scene times and motion. Fonts, foods, icons and logos come from [`../design`](../design).

```bash
npm install
music/fetch.sh
./build.sh
```

`npx hyperframes snapshot . --at 5,12` renders single frames after a build.

## Record it again

The scenes are in [`PreviewFootageUITests.swift`](../../RecipesUITests/PreviewFootageUITests.swift), with the recipes in
[`ScreenshotData/`](../../ScreenshotData).

```bash
./record.sh <simulator-udid> <derived-data-dir> Hero Cook Plan Shop
./cut.sh
```

Set the times in [`cut.sh`](cut.sh) to match the new recordings. Starting the first timer asks about notifications; record Cook twice, and the second
take has no question in it.
