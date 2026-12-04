# Tasks

Group 2 is work in the repository `moonrockz/moon-lander`. Groups 3 and 4 are the first pull request here, and groups 5 to 8 the second one.

## 1. Check the open points

- [x] 1.1 Make the two archives of the macOS app by hand, get them with the HTTP client of the command on a Mac, unpack them into `~/Applications` and open the app. Verify that macOS shows no message that blocks it, that Spotlight finds it, and that the link in `desktop/<instance>` starts it. If macOS blocks the app, stop and ask the user.
- [x] 1.2 Build the engine files two times on machines of GitHub for each platform, and compare their IDs. Verify that an app from one machine starts on another one after it is put together from two archives, on Windows, macOS and Linux x64. Write the results into the design.

## 2. Log files in moon-lander

- [x] 2.1 Propose an OpenSpec change in moon-lander that changes `logging-sinks`: the runtime on wasm with `moonrun`, and an ownership that ends with the process on native and wasm. Verify with `openspec validate --strict` there.
- [x] 2.2 Make both changes. Verify with the tests of the runtime on native, wasm and js, and with a test that kills a process during a write and then starts a new writer.
- [x] 2.3 After the user approves the merge and the release, use the new version of the logging and configuration modules in `apps/cli`. Verify with `mise run test` and `mise run test:launch`.

## 3. Traits and rules of the app

- [x] 3.1 Add the types of a release, its list, an installed app and the steps of an installation to `apps/desktop`, with the list in its JSON form. Verify with unit tests on four targets for each rule, a newer format and a file name with a separator.
- [x] 3.2 Add the traits `DesktopProvider` and `ReleaseSource`, and the pure plan that selects the archives to download. Verify with unit tests for the same engine, a new engine, no app and an app without a version file.
- [x] 3.3 Describe how to write a source and a provider in the README of `apps/desktop`. Verify that its example compiles as a test.

## 4. One installer in the command

- [x] 4.1 Add `desktop install` with `--from`, `--instance` and `--version` and `desktop update` to the contracts, the parser and the help text. Verify with unit tests for `desktop ./install`, `upgrade`, and each wrong argument.
- [x] 4.2 Move the parts of `scripts/desktop-install.mbtx` that change the machine into `ArchiveProvider`, with the source of a folder. Verify that each installer test of the script is now a test of the package and passes on Windows, macOS and Linux, also on wasm.
- [x] 4.3 Make the script build the files of a release, and install them with `--from`. Verify `mise run desktop:install` on Windows, on a Mac and on Linux x64, with an update, an app that runs and a second instance.
- [x] 4.4 Add the shortcut on Windows and the folder `~/Applications` on macOS, with the name of the instance in the bundle and the search for the helper of Proton (INS-3). Verify with tests for the names, another app with the same name and a trial folder, and by hand in both menus, with two instances and a bundle with another name on a Mac.
- [x] 4.5 Add the record `desktop.installed` with its schema, and the messages of both commands. Verify with tests of the commands with a provider in memory, for each scenario of `cli/desktop-install` that needs no network.
- [x] 4.6 Update the guide of the desktop window, `apps/desktop-host/README.md` and AGENTS.md for the new place of the installer. Verify with `mise run lint` and `mise run validate`.

## 5. Settings

- [x] 5.1 Read the configuration files on Windows, and let `config show` work there. Verify with tests for Windows paths in memory, and with the real command on Windows.
- [x] 5.2 Add the types and the parser for the sections `download`, `desktop` and `logging`. Verify with tests on each side of each rule, and that no text of a login is in an error, in `Show` or in `Debug`.
- [x] 5.3 Load these sections from the system, the user and the environment only, with the warning for a file of a project, also in `config show`. Verify with the scenarios of `cli/configuration`, and with one test that has `desktop.source` in a cloned repository.
- [x] 5.4 Describe the sections and their files in a guide. Verify that a test reads the example of the guide without a warning.

## 6. Downloads

- [x] 6.1 Add the pure rules for the proxy of a host, `NO_PROXY` and allowed addresses to `apps/desktop`. Verify with unit tests and a property law in `tests/` for host names.
- [x] 6.2 Add `Downloads` with the proxy, the login, the certificates, the redirects and the limits. Verify on native and wasm against a local server and a local proxy for each scenario of `cli/downloads`.
- [x] 6.3 Add the sources for GitHub and for a mirror, and connect both commands to them, with the progress line. Verify with a local mirror: a first installation, an update with the same engine, a damaged archive, a server that stops, and Ctrl+C.
- [x] 6.4 Let `mission-control desktop` name `desktop install` when no app is there. Verify with the tests of the command.

## 7. Log

- [x] 7.1 Give the provider and the downloads a logger, and write the log file and the output of `--verbose`. Verify with a logger in memory that no login and no query of an address is in an event, and with the real command on native and wasm that a run after Ctrl+C writes its log.
- [x] 7.2 Describe the log in the guide. Verify that the paths in the guide are the ones that the command prints on each system.

## 8. Release

- [x] 8.1 Add the build jobs and the check jobs for the three platforms to the Release workflow, with the files in `dist/` and in `checksums.txt`. Verify with a run with `dry_run` that each check job passes.
- [x] 8.2 Let `release:github` and `release:status` need the files of the app. Verify with the script tests for a release without `desktop.json`.
- [x] 8.3 Change the guide, the front page of the docs site and the README files from "build the app" to `mission-control desktop install`, with the folders to delete, the hosts for a proxy and Smart App Control. Correct the list of published modules in AGENTS.md. Verify with `mise run check:site` and `mise run test:site`.
- [ ] 8.4 Build the command for Linux x64 with glibc, with the static one in its own file, and check an encrypted connection in the workflow. Verify with the script tests and with a run with `dry_run`, also on a Linux machine that is not a runner.
- [ ] 8.5 Check the complete change: `mise run check`, `mise run test:scripts` and `openspec validate --all --strict`, and an installation from the files of the `dry_run` on Windows, on a Mac and on Linux x64.

## Workflow follow-up

- Ask the user before each merge and before the release.
- After the release, run `mission-control desktop install` on Windows, on a Mac and on Linux x64 with the released command.
- Archive the change.
