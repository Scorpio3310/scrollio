# Assets

The pictures of the repository's `README.md`. Nothing here is loaded by the app: run-time
images belong in `Scrollio/Assets.xcassets`, and the app icon is `Scrollio/AppIcon.icon`
(an Icon Composer file).

`readme/`:

- `app-icon.png`: the app icon, from the `AppIcon.icns` of a build.
- `<pane>-light.png` and `<pane>-dark.png` (`scrolling`, `buttons`, `app`, `mouse`,
  `welcome-guide`): a whole window on a violet backdrop, at 2x. `app` is Safari's page in
  Apps on its own Shortcut Ring, `welcome-guide` a step of the Welcome Guide.
- `tile-<pane>-light.png` and `tile-<pane>-dark.png` (`buttons`, `gestures`, `ring`,
  `app`, `thumb-wheel`, `mouse`): a part of a window, for the table under "Why Scrollio".
- `make.sh`, with `frame.swift` and `tile.swift`: makes both from photographs of the
  windows.

To make them again:

1. Photograph the windows. `PreferencesWindowRenderTests.testRenderReadmePictures` and
   `WelcomeGuideRenderTests.testRenderReadmePicture` write `readme-<pane>-<appearance>.png`
   to the folder in `TEST_RUNNER_SCROLLIO_SHOTS_DIR`; the comment of the first has the
   command, and says how to get the numbers in US format. Each window is on the screen for
   a moment (a Retina display that is awake), and holds only the tests' sample data.
2. `assets/readme/make.sh <that folder>`.
3. Look at the pictures: a tile is cut at fixed places, so a pane that changed may need
   other ones (in `make.sh`).
