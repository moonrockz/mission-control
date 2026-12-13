# Tasks

## 1. Select and lock sources (moonbase-0ex)

- [ ] 1.1 Add typed approvals, lock codecs and origin reports to the contracts, tools and dictionary. Verify format 1 bytes, format 2 round trips, invalid combinations and digest independence in the contracts and `tests/tools-bundle-laws`. Document the two digests. Close review finding P2 (revision) by asserting the lock and report use the Git commit, package checksum and directory digest respectively.
- [ ] 1.2 Read ZIP, tar.gz, npm and Maven packages in memory. Test checksums, limits, links, collisions, missing roots, invalid entries outside the root and truncated archives. Document the accepted layouts.

## 2. Retrieve approved revisions (moonbase-0ex)

- [ ] 2.1 Add Git and HTTPS transfers through the provider. Test a temporary Git repository, lightweight and annotated tags, tag movement, subdirectories, an isolated GitHub release transfer, missing tools, failed transfers and local settings. Document prerequisites and exact pins.
- [ ] 2.2 Exercise all channels in `tests/tools-bundle-acceptance`. Verify one digest, independent package checksums, no package script execution, mixed dependencies, conflicting pins, offline replay, interrupted updates and rollback. Check dictionary provenance and legacy output. Address review finding P2 (platform coverage) by adding the channel tests to the smoke action and verifying them locally.

## 3. Verify the consumer journey (moonbase-0ex)

- [ ] 3.1 Run each consumer guide example with the tools and isolated sources. Compare the installed vocabulary across channels. Record the results and platform coverage in #184. Run Strict checks before landing.

## Workflow follow-up

- Archive after review and verification. Require Windows and macOS checks on the integration pull request and confirm the channel tests ran on both before closing the platform finding. Close the tracker after the merge.
