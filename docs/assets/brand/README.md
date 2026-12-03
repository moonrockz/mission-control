# Mission Control brand assets

Full-size 1024x1024 PNG originals live here:

- `mission-control-mark.png`: Standalone Moonrockz bunny flight director at the Mission Control console, transparent background.
- `mission-control-icon.png`: Circular midnight-navy app icon and favicon source, transparent background.
- `icons/`: Derived PNG and ICO icon sizes (`16`, `32`, `48`, `64`, `180`, `192`, `512` and multi-size `favicon.ico`).
- `icons/mission-control.ico` and `icons/mission-control.icns`: the icon of the desktop app on Windows (`16` to `256`) and macOS (`16` to `1024`), from `mission-control-icon.png`.

`mise run web:bundle` writes `icons/favicon-32.png` into `pkgs/server/ui/icon.mbt`, as the icon of the web UI. Run it after a change of that file.

Deployment copies for the docs site live in `site/assets/brand/` (`logo-64.png`, `favicon.ico`, derived icons, and a 512x512 `mascot.png`). Files under `docs/assets/` are excluded from site discovery.
