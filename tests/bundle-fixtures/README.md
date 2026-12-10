# Bundle fixtures

Each folder here is a small consumer repository with an installed copy of one bundle of
`mission-control-tools` and its lock. The tasks of each fixture compare the bundle in the tools
CLI of this checkout with the installed copy.

| Folder | Bundle | Install | Check |
| --- | --- | --- | --- |
| `moonrockz-design/` | `moonrockz-design` OpenSpec schema | `mise run openspec:install` | `mise run openspec:check` |
| `factory/` | `factory` skills, with `--agents all` | `mise run factory:bundle:install` | `mise run factory:bundle:check` |

The `html-design` fixture is in `tests/openspec-ext-fixtures/`.

Do not edit the files of a fixture. Change the source of the bundle, run `mise run tools:bundles`,
and then run the install task of the fixture. The version in each lock follows the tools version:
`moonx scripts/versions.mbtx set-tools X.Y.Z` changes it.
