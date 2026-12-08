---
title: Run Rego policies in OPA Wasm hosts
summary: Make one policy.wasm from Rego sources with moonrockz/rego, and evaluate it with the OPA SDKs for npm and Java, in Node.js, in browsers and on the JVM.
order: 6
---
# Run Rego policies in OPA Wasm hosts

`moonrockz/rego` can put a policy and its engine into one file, `policy.wasm`.
The file has the ABI 1.3 of the modules that `opa build -t wasm` makes. The OPA
SDKs for npm and Java load it without a change.

You need three things:

- The module `moonrockz/rego`, which has the bundler.
- The engine file `rego-engine-vX.Y.Z.wasm` of the same version, from the
  [GitHub releases](https://github.com/moonrockz/mission-control/releases). The
  releases after v0.6.0 have it.
- A host with WasmGC. See [Hosts](#hosts).

## Write a policy

Put this policy into the file `allow.rego`:

```rego
package demo

default allow := false

# An editor can write until the end of the access.
allow if {
	input.action == "write"
	"editor" in data.roles[input.user]
	time.now_ns() < data.access_ends_ns
}
```

## Make the policy module

Make a MoonBit module with a program that calls the bundler:

```shell
mkdir make-policy
```

Put this text into `make-policy/moon.mod`:

```moonbit notest
name = "example/make-policy"

version = "0.1.0"
```

Put this text into `make-policy/moon.pkg`:

```moonbit notest
pkgtype(kind: "executable")

import {
  "moonbitlang/core/env",
  "moonbitlang/x/fs",
  "moonrockz/rego/bundle",
  "moonrockz/rego/policy",
}
```

Put this text into `make-policy/main.mbt`:

```moonbit notest
fn make(engine : String, source : String, out : String) -> Unit raise {
  let engine = @bundle.EngineModule(@fs.read_file_to_bytes(engine))
  let definition = @policy.ModuleDefinition(
    sources=[@fs.read_file_to_string(source)],
    entrypoints=[@policy.Entrypoint("demo/allow")],
  )
  @fs.write_bytes_to_file(out, @bundle.bundle(engine~, definition~))
}

fn main {
  guard @env.args() is [.., engine, source, out] else {
    println("Give the engine file, the Rego file and the output file.")
    @env.exit(2)
  }
  make(engine, source, out) catch {
    error => {
      println("\{error}")
      @env.exit(1)
    }
  }
}
```

Add the libraries. Use the version of your engine file for `moonrockz/rego`:

```shell
cd make-policy
moon add moonrockz/rego@X.Y.Z
moon add moonbitlang/x@0.5.8
```

Then make the module:

```shell
moon run . --target js -- ../rego-engine-vX.Y.Z.wasm ../allow.rego ../policy.wasm
```

The bundler does no I/O, and equal arguments give equal bytes. It compiles the
policy first, so an error in the policy stops here and not in your service.

A `ModuleDefinition` also takes these arguments:

| Argument | Use |
| --- | --- |
| `sources` | The text of each Rego file. Data comes from the host. |
| `entrypoints` | The rules or packages that a host can evaluate, such as `demo/allow` |
| `host_builtins` | The name and the number of arguments of each function that the host gives, for example `HostSignature(BuiltinName("http.send"), HostArity(1))`. `BuiltinName` is in `moonrockz/rego/builtins`. |
| `step_budget` | The most steps of one evaluation. The default is 10,000,000. |

`time.now_ns`, `rand.intn` and `uuid.rfc4122` are always functions of the host.
The host must give the ones that your policy calls.

## Evaluate it in Node.js

Install the SDK in the folder of `policy.wasm`:

```shell
npm install @open-policy-agent/opa-wasm@1.10.0
```

Put this program into `allow.mjs`:

```js
import { readFileSync } from "node:fs";
import opa from "@open-policy-agent/opa-wasm";

const policy = await opa.loadPolicy(readFileSync("policy.wasm"), undefined, {
  "time.now_ns": () => Date.now() * 1e6,
});
policy.setData({
  roles: { alice: ["editor"] },
  access_ends_ns: Date.parse("2100-01-01") * 1e6,
});

for (const user of ["alice", "bob"]) {
  const [{ result }] = policy.evaluate({ action: "write", user }, "demo/allow");
  console.log(user, result);
}
```

```shell
node allow.mjs
```

```text
alice true
bob false
```

An entrypoint that is undefined gives an empty list, as with OPA.

The second argument of `loadPolicy` is the memory. The SDK gives 5 pages of
64 KiB, and the memory grows when it must. The module needs more at the start
when the policy sources are larger than about 300 KB. Then give the number of
pages, for example `20`.

The same code works in a browser, with the bytes from `fetch`.

## Evaluate it in Java

Add `org.openpolicyagent:opa-java-wasm:2.1.1` from Maven Central to your build.
Put this program into `Allow.java`:

```java
import java.nio.file.Path;
import org.openpolicyagent.wasm.OpaBuiltin;
import org.openpolicyagent.wasm.OpaPolicy;
import com.fasterxml.jackson.databind.node.LongNode;

public class Allow {
  public static void main(String[] args) {
    OpaPolicy policy = OpaPolicy.builder()
        .withPolicy(Path.of("policy.wasm"))
        .addBuiltins(OpaBuiltin.from("time.now_ns",
            (instance) -> LongNode.valueOf(System.currentTimeMillis() * 1_000_000)))
        .build();
    policy.entrypoint("demo/allow");
    policy.data("{\"roles\": {\"alice\": [\"editor\"]}, \"access_ends_ns\": 4102444800000000000}");

    for (String user : new String[] {"alice", "bob"}) {
      System.out.println(policy.evaluate("{\"action\": \"write\", \"user\": \"" + user + "\"}"));
    }
  }
}
```

With the SDK and its dependencies in the folder `jars`, run it with:

```shell
java -cp "jars/*" Allow.java
```

```text
[{"result":true}]
[{"result":false}]
```

The SDK compiles the module to JVM bytecode. It prints a warning that it
interprets one large function. This is the start function, and it runs one time.

Give the input to each call of `evaluate`. The call without an argument uses the
last input again and never frees the memory of the results.

## Hosts

The engine uses the garbage collector of the host, so the host needs WasmGC.
Node.js 22 and later have it, and Node.js 20 does not. The tests use Node.js 24,
Chromium 156, Firefox 157, WebKit 27.2 and the Java SDK 2.1.1 with Endive 1.2.0.

The Go SDK of OPA does not run these modules. Its Wasm runtime has no WasmGC, and
it copies the raw values from the memory of an OPA module.

Rules, functions and nested data use the stack of the host. The table has the
largest depths that worked in a list with large steps:

| Host | Rules that call one after the other | Nested JSON arrays |
| --- | --- | --- |
| Node.js 24, Chromium | 500 | 2,000 |
| Firefox, WebKit | 1,000 | 4,000 |
| Java SDK with the compiler | 500 | 2,000 |
| Java SDK with the interpreter | 2,000 | 2,000 |

## Errors and limits

Each evaluation has a limit of steps, and OPA has none. When an evaluation
reaches the limit, or when the stack is full, `evaluate` fails with an error. The
next evaluation works.

10,000,000 steps need less than 1 second in Node.js and in the browsers, and
about 6 seconds in the Java SDK. The interpreter of the Java SDK
(`disableCompiler()`) needs about 2 minutes. Use a smaller `step_budget` for it.

A module has about 490 KB plus the policy sources. An OPA module of a small
policy has about 136 KB.

## Differences from OPA

The results are the same as those of OPA, with these differences:

- OKF Rego classifiers (`classify:` rules with `rego:` and standalone `.rego`
  rules with `custom.okf.classifier`) run only in the native OKF evaluator and
  do not run in the OPA Wasm form of a policy.

- The engine has its own set of builtins. `net.cidr_contains`,
  `net.cidr_intersects` and `net.cidr_overlap` are in an OPA module, but not in
  the engine. List them as host builtins and write them in the host. `hex.encode`
  is in the engine, but not in an OPA module.
- The order of strings with characters above U+FFFF is different, for example in
  `sort`.
- A number with an exponent above 32,768 is an error.
- The order of the items of a set is different in the JSON text of a result. JSON
  has no sets, so compare such a list without its order.
- Half of a surrogate pair in a JSON string, such as `"\ud83d"`, becomes the
  character U+FFFD. OPA stops with an error. `JSON.stringify` writes such a text
  for a string that was cut inside an emoji.
- The JSON parser is stricter for other texts. `opa_json_parse` refuses `[1,]` and text after the
  value. The SDKs write correct JSON, so this concerns only a host without an SDK.
