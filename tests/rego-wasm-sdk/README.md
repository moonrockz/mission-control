# Policy modules in the OPA SDKs

`mise run test:rego-wasm` makes a policy module for each folder in `cases/`, one with the bundler of `moonrockz/rego` and one with the pinned `opa build`. It runs both in the npm SDK and in the Java SDK. `mise run test:browser` runs the modules of the bundler in Chromium, WebKit and Firefox. `mise run test:rego-wasm -- engine <file>` bundles each case with a given engine file and runs it in Node.js. The Release workflow checks the file of the release with it.

| File | Contents |
| --- | --- |
| `cases/<name>/*.rego`, `cases/<name>/case.json` | The cases |
| `cases.mjs`, `compare.mjs` | A case in the npm SDK, and the comparison of results |
| `policy.test.mjs` | Each case in Node.js, with the module of the bundler |
| `opa.test.mjs` | Each case in Node.js, with the module of `opa build` |
| `abi.test.mjs` | The exports that the SDKs do not use, without an SDK |
| `bundler.test.mjs` | The bundler with wrong engine files |
| `JavaSdk.java`, `java.test.mjs`, `jars.sha256` | Each case in the Java SDK, with the compiler and the interpreter of Endive |
| `browser/` | Each case in the browsers |

## A case

```json
{
  "entrypoints": ["demo/roles"],
  "builtins": { "http.send": { "arity": 1, "answers": [{ "status_code": 200 }] } },
  "data": {},
  "budget": 1000,
  "evaluations": [{ "entrypoint": "demo/roles", "input": {}, "result": ["a", "b"], "sets": [[]] }]
}
```

- `builtins` has the host builtins. Each call takes the next value of `answers`, and the last one stays. With `"echo": true` the result is the list of the arguments.
- `data` and `budget` are optional. The bundler uses its default budget without `budget`.
- `input` is optional. Without it, the input is undefined.
- `result` is the expected value. An evaluation without `result` and without `error` must be undefined. `error` is a part of the message of an evaluation that fails.
- `sets` has the paths of the result that are sets, because JSON has no sets. A path is a list of keys, and `"*"` is each key. `[]` is the complete result.
- `opa` has the `result` or the `error` of the module of `opa build`, where it is different. Each known difference has its own evaluation in `cases/differences`.
