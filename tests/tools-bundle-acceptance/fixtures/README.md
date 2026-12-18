# Governance distribution fixtures

Each package contains the two files in `standards/governance` at commit
`3995fcf7`. The tests use these small files to exercise real encoders without
installing a JDK or npm on each test machine. Packaging times can vary.
Review any new checksums before replacing a fixture.

In a temporary copy, set `export COPYFILE_DISABLE=1 TZ=UTC` and run
`touch -t 202601010000 governance/standards.json governance/terms.ttl governance`.

- `rules.zip` came from `zip -Xqr rules.zip governance`.
- `rules.tar.gz` came from `tar --format=ustar --uid 0 --gid 0 --uname root --gname root -cf - governance | gzip -n >rules.tar.gz`.
- `rules.jar` came from `jar --create --file rules.jar --date=2026-01-01T00:00:00Z META-INF/standards` with the folder under `META-INF/standards`.
- `governance-2.0.0.tgz` came from `npm pack --ignore-scripts --offline` in a folder with `governance` and this `package.json`.

```json
{"name":"governance","version":"2.0.0","scripts":{"install":"echo unexpected > executed"}}
```

The installer reads data only. The marker file must stay absent.
