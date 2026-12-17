## ADDED Requirements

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
