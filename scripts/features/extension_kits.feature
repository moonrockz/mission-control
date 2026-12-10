Feature: Guest kits of the extension contract
  The script builds the module of the example extension of each guest kit, and
  tests the kits and the modules.

  Scenario: Build command
    When the script gets the arguments "build"
    Then the job is "build"

  Scenario: Test command
    When the script gets the arguments "test"
    Then the job is "test"

  Scenario: No command
    When the script gets the arguments ""
    Then the job is "usage error"

  Scenario: Two commands
    When the script gets the arguments "build test"
    Then the job is "usage error"

  Scenario: Unit tests of the TypeScript kit check the types first
    When the script plans the unit tests of the "typescript" kit
    Then the commands are:
      """
      tsc --noEmit -p kits/typescript
      bun test --cwd kits/typescript
      tsc --noEmit -p kits/examples/release-notes/typescript
      """

  Scenario: Unit tests of the Scala kit start no build server
    When the script plans the unit tests of the "scala" kit
    Then the commands are:
      """
      scala-cli test kits/scala --server=false --js-cli-on-jvm
      """

  Scenario: Build of the TypeScript example
    When the script plans the build of the "typescript" example
    Then the commands are:
      """
      bun build kits/examples/release-notes/typescript/src/index.ts --format=cjs --outfile=_build/extension-kits/typescript/index.js
      extism-js _build/extension-kits/typescript/index.js -i kits/examples/release-notes/typescript/index.d.ts -o _build/extension-kits/release-notes-typescript.wasm
      """

  Scenario: Build of the Scala example
    When the script plans the build of the "scala" example
    Then the commands are:
      """
      scala-cli --power package kits/examples/release-notes/scala/ReleaseNotes.scala --js --js-mode release -o _build/extension-kits/scala/index.js -f --server=false --js-cli-on-jvm
      bun build _build/extension-kits/scala/index.js --format=cjs --outfile=_build/extension-kits/scala/bundle.js
      extism-js _build/extension-kits/scala/bundle.js -i kits/examples/release-notes/scala/index.d.ts -o _build/extension-kits/release-notes-scala.wasm
      """

  Scenario: Build of the guest with one export
    When the script plans the build of the guest with one export
    Then the commands are:
      """
      bun build tests/extension-kits-acceptance/guests/outline-only/index.ts --format=cjs --outfile=_build/extension-kits/outline-only/index.js
      extism-js _build/extension-kits/outline-only/index.js -i tests/extension-kits-acceptance/guests/outline-only/index.d.ts -o _build/extension-kits/outline-only-typescript.wasm
      """

  Scenario: Modules of a build
    When the script plans its builds
    Then the modules are:
      """
      _build/extension-kits/release-notes-typescript.wasm
      _build/extension-kits/release-notes-scala.wasm
      _build/extension-kits/outline-only-typescript.wasm
      """

  Scenario: Tool on Linux
    When the script looks for the Extism JavaScript tool on "Linux"
    Then the tool is "the name extism-js"

  Scenario: Tool on macOS
    When the script looks for the Extism JavaScript tool on "macOS"
    Then the tool is "the name extism-js"

  Scenario: Tool on Windows with a file extension
    Given a folder of PATH has the file "extism-js.exe"
    When the script looks for the Extism JavaScript tool on "Windows"
    Then the tool is "the name extism-js"

  Scenario: Tool on Windows without a file extension
    Given a folder of PATH has the file "extism-js"
    When the script looks for the Extism JavaScript tool on "Windows"
    Then the tool is "a copy with the ending .exe"

  Scenario: Tool that is not installed on Windows
    When the script looks for the Extism JavaScript tool on "Windows"
    Then the tool is "absent"
