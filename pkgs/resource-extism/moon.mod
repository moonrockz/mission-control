name = "moonrockz/resource-extism"

version = "0.14.0"

import {
  "moonrockz/resource@0.14.0",
  "moonrockz/expect@0.7.0",
  "moonrockz/extism@0.3.1",
  "moonbitlang/x@0.5.8",
}

description = "The extension host of Mission Control for the native target: it loads the WebAssembly module of an extension with moonrockz/extism and runs its calls inside limits"

repository = "https://github.com/moonrockz/mission-control"

license = "Apache-2.0"

keywords = [ "extension", "wasm", "extism", "sandbox" ]

readme = "README.md"

preferred_target = "native"
