# Tasks

## 1. File for Windows on ARM

- [x] 1.1 Add the target `windows-arm64` to `scripts/dist.mbtx` with the program of `windows-x64`, for the CLI only. Verify with the scenarios in `scripts/features/dist.feature` for the archive, the folder of the build and the list of outputs.
- [x] 1.2 Expect the file in each release after 0.6.0 in `scripts/release.mbtx`. Verify with the scenarios in `scripts/features/release.feature` for 0.6.0 and 0.6.1.
- [x] 1.3 Start the command of the file on `windows-11-arm` in `.github/workflows/release.yml`. Verify with the Release run of the pull request, which builds the files and publishes nothing.

## 2. Documentation

- [x] 2.1 Describe the file in the README, and give the line for v0.6.0 and earlier releases in the README and in `docs/guides/getting-started.md`. Verify the line on a machine with Windows on ARM.
