# Release Environment Protection Check

Enforces the protected GitHub Environment boundary on `.github/workflows/release.yml` (closes `P1-3`):

1. Jobs `publish`, `release`, and `promote` MUST all exist in `.github/workflows/release.yml`.
2. Each of `publish`, `release`, and `promote` MUST declare a protected `environment:` (for example `environment: release-production` restricted to `main` and `v*` refs) so a topic-branch workflow edit cannot access `MOONCAKES_USER_TOKEN` or publish/promote to production.
3. The `publish` job MUST check out `needs.plan.outputs.commit-sha` so no-rebuild promotion always publishes the exact attested commit rather than moving `main`.
