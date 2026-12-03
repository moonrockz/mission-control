# OpenSpec extension fixture

This folder is a small consumer repository of the `html-design` extension. It has the files that
`mission-control-tools openspec install` writes, and the ownership lock.

Mission Control does not use `html-design` for its own changes. It uses the `mission-control` schema in
`openspec/schemas/`, with the design in `design.md`. The fixture lets `mise run openspec:check` and the tools release compare the bundle
with an installed copy.

Do not edit the files under `openspec/schemas/`. Change `apps/openspec-ext/bundle.mbt` and run
`mise run openspec:install`.
