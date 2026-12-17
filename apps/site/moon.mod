name = "moonrockz/mission-control-site"

// Tooling and site code must never publish. The pinned toolchain rejects private publication.

private = true

version = "0.19.0"

import {
  "moonrockz/telescope@0.6.0",
  "moonrockz/expect@0.7.0",
  "moonbitlang/async@0.22.10",
  "bobzhang/beautiful_mermaid@0.2.0",
}

description = "Static docs site generator for Mission Control, excluded from publication"

repository = "https://github.com/moonrockz/mission-control"

license = "Apache-2.0"

readme = "README.md"

preferred_target = "native"
