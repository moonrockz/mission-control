# Tasks

## 1. A build that people can download

- [x] 1.1 Add the term `Fast-track build` to the project dictionary. Verify that `dictionary show` gives it.
- [ ] 1.2 Add the build identity to the contracts and write it before a build. Verify the output of `mission-control version` for a stable, an insiders and a source build, the default instance, feature flags when a stable release has the same version, and that a source build has the same output as before.
- [ ] 1.3 Add the typed plan of a fast track: channel, ref, administrator, platforms, number and the list `Not checked`. Verify each scenario of `Start of a fast-track build`, `Known gaps` and `Number and tag of a build`, and laws: a number is never used again, and each check of a stable release is in the list or has a passed run.
- [ ] 1.4 Add `fast-track.yml`, which publishes the files of each platform alone, and let `release.yml` refuse the two channels. Verify in a test of the workflow files that no job waits for another platform, that no job uses `release-production`, and that a wrong checksum or a program that does not start stops its file.
- [ ] 1.5 Let the owner create the environment `release-insiders`, and start the first insiders build. Verify its page, the files and the time to the first file, and that `releases/latest` is still the stable release.

## 2. Checks after the publication

- [ ] 2.1 Start the remaining checks and write the results to the page. Verify a pass, a failure, a check that never got a machine, and a commit whose CI still runs.
- [ ] 2.2 Write the list of the newest good build. Verify a late failure, a channel with no good build, a platform that is not ready, and two runs that end at the same time.
- [ ] 2.3 Remove the files of old builds. Verify that the newest ten, the newest good build and each tag stay.

## 3. Install and update

- [ ] 3.1 Add `--channel` to `desktop install` and `desktop update`. Verify each scenario of `app/desktop-releases`, a mirror, and an installed build with a failed check.
- [ ] 3.2 Show the channel, number and commit in the settings of the web UI. Verify in the browser tests for a stable and an insiders build.

## 4. Documentation

- [ ] 4.1 Add a guide for insiders builds with the warning about shared files, and a section in the release guide for administrators. Verify that each command runs as written against the first insiders build.
