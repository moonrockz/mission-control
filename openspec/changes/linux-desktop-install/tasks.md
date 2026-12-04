# Tasks

## 1. Install the app on Linux

- [x] 1.1 Add the place of an app on Linux and its menu entry to `moonrockz/mission-control-desktop`, and print both from `apps/desktop-host/place`. Verify with unit tests on four targets for the paths, the characters of a path in the entry, and a trial folder.
- [x] 1.2 Make `scripts/desktop-install.mbtx` put the app together on Linux, with the launcher, the shared engine, the removal of unused engines, the check for an app that runs and the menu entry. Verify with script tests on Ubuntu for two instances, two engines, a copy that did not end and a program that runs.
- [x] 1.3 Install `dev` and a second instance on a Linux x64 machine. Verify the sizes, that both windows are open at the same time, the keyboard, the start from the application menu with its icon, and that a run stops while the app runs.
- [x] 1.4 Update the guide of the desktop window, the README files and AGENTS.md. Verify with `mise run lint` and `mise run validate`.
- [x] 1.5 Give the keyboard to the page when the outer window gets the focus again. Verify on Hyprland with 10 starts on a hidden workspace, 5 starts on a visible one and 5 raises: Ctrl+K opens the palette in each one.
