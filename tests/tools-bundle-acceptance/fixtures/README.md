# Governance distribution fixtures

Each package contains the two files in `standards/governance` at commit
`f5f331e4`. The tests use these small files to exercise real encoders without
installing a JDK or npm on each test machine. Packaging times can vary.
Review any new checksums before replacing a fixture.

- `rules.zip` came from `zip -qr rules.zip governance`.
- `rules.tar.gz` came from `tar -czf rules.tar.gz governance`.
- `rules.jar` came from `jar --create --file rules.jar META-INF/standards` with the folder under `META-INF/standards`.
- `governance-1.0.0.tgz` came from `npm pack --ignore-scripts --offline` in a folder with `governance` and this `package.json`.

```json
{"name":"governance","version":"1.0.0","scripts":{"install":"echo unexpected > executed"}}
```

The installer reads data only. The marker file must stay absent.
