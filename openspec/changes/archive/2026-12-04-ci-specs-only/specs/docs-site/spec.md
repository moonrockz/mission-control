# Spec Delta

## MODIFIED Requirements

### Requirement: CI verification and GitHub Pages deployment
The CI workflow SHALL build, check, and browser-test the `next` tree on every pull request run that tests code (see `tooling/ci`) with read-only permissions and without deploying, and the Site workflow SHALL assemble the versioned site and deploy to GitHub Pages only on `refs/heads/main`, and not for a push that changes only requirement files.

#### Scenario: Pull request site check
- **WHEN** a pull request with new code runs the CI workflow
- **THEN** the `site` job calls `site-build.yml` with `pages: false` and `ci-ok` requires it to succeed

#### Scenario: Push with only requirements
- **WHEN** a push to `main` changes only files in `openspec/specs/` and `openspec/changes/`
- **THEN** the Site workflow does not run, because the site has no page of these files
