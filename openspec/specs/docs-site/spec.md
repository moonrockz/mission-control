# docs-site Specification

## Purpose

Build, verify, assemble, and deploy the Mission Control documentation site to GitHub Pages with `moonrockz/telescope`, keeping domain boundaries typed and versioned release archives automated.

## Requirements

### Requirement: Private Telescope site consumer
The documentation site generator SHALL be a private workspace member at `apps/site` (`moonrockz/mission-control-site`) that builds static HTML with `moonrockz/telescope@0.6.0`, renders `mermaid` and `layers` fenced blocks at build time, applies dual-theme Shiki syntax highlighting, and keeps all published modules free of site dependencies.

#### Scenario: Build and check the next tree
- **WHEN** a contributor runs `mise run build:site -- --main --tree next` and `mise run check:site -- --tree next`
- **THEN** the generator writes `_site/next/` with the base path `/mission-control/next/`, renders inline SVG diagrams and layer stacks, highlights fenced code blocks, verifies the islands gzip budget, and passes all Telescope link and resource checks

### Requirement: Typed CLI and source policy boundaries
The site driver SHALL parse CLI arguments once into typed values (`LocalPath`, `Port`, `TreePrefix`, `BasePath`, `Command`) before running native I/O, and SHALL reject draft pages in `--main` builds, untested `moonbit` fences under `docs/`, tracked or unexcluded files under `docs/superpowers/`, and symlinks escaping the project root.

#### Scenario: Untested MoonBit fence in docs
- **WHEN** a Markdown file under `docs/` contains a `moonbit` fenced block without `notest`
- **THEN** the site build fails and reports the source file path

#### Scenario: Invalid CLI port
- **WHEN** the site driver receives `--port 0` or `--port 65536`
- **THEN** argument parsing fails with a typed `ArgumentError` and exits with status 2

### Requirement: Bounded versioned release assembly
The site assembler SHALL parse GitHub release tags into bounded `ReleaseVersion` values and `versions.since` into a bounded `MinorLine` value (1 to 9 ASCII digits per component with no leading zeros), SHALL ignore drafts, prereleases, non-workspace tags such as `tools-vX.Y.Z`, overflowing tags, and lines below `versions.since`, and SHALL select the highest semantic version per minor line.

#### Scenario: Overflowing release tag ignored
- **WHEN** the release list contains `v0.3.4294967296` alongside `v0.3.2` with `versions.since` set to `0.3`
- **THEN** the assembler rejects the overflowing tag and selects `v0.3.2`

#### Scenario: No release at or above versions.since
- **WHEN** no published non-prerelease `vX.Y.Z` release meets `versions.since`
- **THEN** the assembler publishes the `next` tree at the site root with the pre-release banner and writes `versions.json` with `latest: null`

#### Scenario: Missing release site asset
- **WHEN** a selected release lacks its `site-<minor>.tar.gz` asset
- **THEN** the assembler fails before deployment and names the release tag and expected asset

### Requirement: CI verification and GitHub Pages deployment
The CI workflow SHALL build, check, and browser-test the `next` tree on every pull request run that tests code (see `tooling/ci`) with read-only permissions and without deploying, and the Site workflow SHALL assemble the versioned site and deploy to GitHub Pages only on `refs/heads/main`, and not for a push that changes only requirement files.

#### Scenario: Pull request site check
- **WHEN** a pull request with new code runs the CI workflow
- **THEN** the `site` job calls `site-build.yml` with `pages: false` and `ci-ok` requires it to succeed

#### Scenario: Push with only requirements
- **WHEN** a push to `main` changes only files in `openspec/specs/` and `openspec/changes/`
- **THEN** the Site workflow does not run, because the site has no page of these files

### Requirement: Release site asset attachment
The Release workflow SHALL build and verify `site-<minor>.tar.gz` for the minor line of the root `moon.mod`, attach it to the GitHub release, and dispatch `site.yml` on `main` after publishing the release.

#### Scenario: Release attaches site archive
- **WHEN** the Release workflow creates a GitHub release for `v0.3.0`
- **THEN** it attaches `site-0.3.tar.gz` alongside the release binaries and triggers `site.yml` on `main`

### Requirement: Independent public homepage

WHEN the Site workflow assembles a site with a stable release, the site assembler SHALL publish the homepage from main at the root, isolate its assets, keep root documentation, search, API and installation targets on the selected release, and preserve the release trees and the development tree.

#### Scenario: Main changes before the next release
- **WHEN** the homepage on main differs from the selected release
- **THEN** the public root shows the new page with its styles, font and pictures, links to stable guides and API, and identifies unreleased pictures or features with links to their development guides

#### Scenario: A release triggers another deployment
- **WHEN** a release with a different homepage becomes the latest release
- **THEN** the root keeps the homepage from main, the stable content advances, and the version selector reaches the release pages and the development page

#### Scenario: Check the page before deployment
- **WHEN** the assembled homepage has a broken resource, an incorrect destination or a regression in keyboard access, contrast or responsive layout
- **THEN** the Site workflow fails before upload
