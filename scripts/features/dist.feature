Feature: Release outputs
  The script builds each native binary separately into _build/binaries/, and packs the binaries and the wasm
  files into dist/. Each native target has one archive. The archive holds one executable at its root. A
  checksums file lists every output.

  Scenario Outline: Name the archive and the binary of each target
    Given the target "<target>"
    Then the archive is "<archive>" and the binary is "<binary>"

    Examples:
      | target       | archive                        | binary      |
      | linux-x64    | mission-control-linux-x64.tar.gz    | mission-control    |
      | linux-x64-musl | mission-control-linux-x64-musl.tar.gz | mission-control |
      | linux-arm64  | mission-control-linux-arm64.tar.gz  | mission-control    |
      | darwin-arm64 | mission-control-darwin-arm64.tar.gz | mission-control    |
      | darwin-x64   | mission-control-darwin-x64.tar.gz   | mission-control    |
      | windows-x64  | mission-control-windows-x64.zip     | mission-control.exe |
      | windows-arm64 | mission-control-windows-arm64.zip  | mission-control.exe |

  Scenario: A misspelled target names no target
    Then the text "linux-x86" names no target

  Scenario Outline: Each target of the CLI has its build
    Given the target "<target>"
    When I plan the build on the host "<host>"
    Then the build is "<build>"

    Examples:
      | target         | host    | build                 |
      | linux-x64      | Linux   | glibc                 |
      | linux-x64-musl | Linux   | zig-cross linux-x64   |
      | linux-arm64    | Linux   | zig-cross linux-arm64 |
      | darwin-arm64   | Linux   | zig-cross darwin-arm64 |
      | darwin-x64     | Linux   | zig-cross darwin-x64  |
      | windows-x64    | Windows | native                |

  Scenario: Windows on ARM has no build of its own
    Given the target "windows-arm64"
    When I plan the build on the host "Windows"
    Then the build is "usage error: windows-arm64 has no build of its own: its archive has the program of windows-x64. Build windows-x64."

  Scenario: The Windows binary needs a Windows host
    Given the target "windows-x64"
    When I plan the build on the host "Linux"
    Then the build is "failure: I build windows-x64 on a Windows host only. Run this on Windows, or download the artifact binary-windows-x64 of the workflow."

  Scenario: A Windows host does not build with zig
    Given the target "darwin-x64"
    When I plan the build on the host "Windows"
    Then the build is "failure: I build darwin-x64 with zig on Linux or macOS only."

  Scenario: The tools for Linux x64 are static
    Given the tools product
    And the target "linux-x64"
    When I plan the build on the host "Linux"
    Then the build is "zig-cross linux-x64"

  Scenario Outline: The tools have no second archive for one program
    Given the tools product
    And the target "<target>"
    When I plan the build on the host "<host>"
    Then the build is "usage error: The release of mission-control-tools has no archive for <target>."

    Examples:
      | target         | host    |
      | linux-x64-musl | Linux   |
      | windows-arm64  | Windows |

  Scenario Outline: Each host builds its targets
    Then the host "<host>" builds "<targets>"

    Examples:
      | host    | targets                                                    |
      | Linux   | linux-x64,linux-x64-musl,linux-arm64,darwin-arm64,darwin-x64 |
      | Windows | windows-x64                                                |

  Scenario Outline: Each program has its own folder and artifact
    Given the target "<target>"
    Then the program is in "<path>"

    Examples:
      | target         | path                                                |
      | linux-x64      | _build/binaries/linux-x64/mission-control-cli.exe      |
      | linux-x64-musl | _build/binaries/linux-x64-musl/mission-control-cli.exe |
      | windows-x64    | _build/binaries/windows-x64/mission-control-cli.exe    |
      | windows-arm64  | _build/binaries/windows-x64/mission-control-cli.exe    |

  Scenario: The program of the tools has its own name
    Given the tools product
    And the target "linux-x64"
    Then the program is in "_build/binaries/linux-x64/mission-control-tools.exe"

  Scenario Outline: The pack step names each missing binary
    Given the built programs "<built>"
    Then the missing binaries are "<missing>"

    Examples:
      | built                                                                    | missing                                                          |
      | linux-x64,linux-x64-musl,linux-arm64,darwin-arm64,darwin-x64,windows-x64 |                                                                  |
      | linux-x64,linux-x64-musl,darwin-arm64,darwin-x64,windows-x64             | linux-arm64                                                      |
      | linux-x64,linux-x64-musl,linux-arm64,darwin-arm64,darwin-x64             | windows-x64                                                      |
      |                                                                          | linux-x64,linux-x64-musl,linux-arm64,darwin-arm64,darwin-x64,windows-x64 |

  Scenario Outline: Only a Windows host builds windows-x64
    Given the OS variable "<os>"
    Then the host is Windows: "<answer>"

    Examples:
      | os         | answer |
      | Windows_NT | yes    |
      | Linux      | no     |
      |            | no     |

  Scenario: Checksums are sorted, in sha256sum format
    Given a file "b.wasm" with the content "b"
    And a file "a.zip" with the content "a"
    Then the checksums are:
      """
      ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb  a.zip
      3e23e8160039594a33894f6564e1b1348bbd7a0088d42c4acb73eeaed59c009d  b.wasm

      """

  Scenario: Missing outputs are named
    Given the expected files "smithy.wasm,smithy-gc.wasm,checksums.txt"
    And the present files "smithy.wasm,checksums.txt"
    Then the missing files are "smithy-gc.wasm"

  Scenario: The tar header has the name, the mode, the size and a checksum
    When I write a tar of the file "smithy" with the content "hello"
    Then the header field at 0 is "smithy"
    And the header field at 100 is "0000755"
    And the header field at 108 is "0000000"
    And the header field at 116 is "0000000"
    And the header field at 124 is "00000000005"
    And the header field at 136 is "00000000000"
    And the header field at 156 is "0"
    And the header field at 257 is "ustar"
    And the header field at 263 is "00"
    And the checksum field is "007203"

  Scenario: The tar is whole blocks and ends with two zero blocks
    When I write a tar of the file "smithy" with the content "hello"
    Then the tar is 2048 bytes long
    And the last 1024 bytes are zero

  Scenario Outline: The data is padded to whole blocks
    When I write a tar of the file "smithy" with <size> content bytes
    Then the tar is <length> bytes long
    And the last 1024 bytes are zero

    Examples:
      | size | length |
      | 0    | 1536   |
      | 511  | 2048   |
      | 512  | 2048   |
      | 513  | 2560   |

  Scenario Outline: Name the archive and the binary of each tools target
    Given the tools product
    And the target "<target>"
    Then the archive is "<archive>" and the binary is "<binary>"

    Examples:
      | target       | archive                                   | binary                    |
      | linux-x64    | mission-control-tools-linux-x64.tar.gz    | mission-control-tools     |
      | linux-arm64  | mission-control-tools-linux-arm64.tar.gz  | mission-control-tools     |
      | darwin-arm64 | mission-control-tools-darwin-arm64.tar.gz | mission-control-tools     |
      | darwin-x64   | mission-control-tools-darwin-x64.tar.gz   | mission-control-tools     |
      | windows-x64  | mission-control-tools-windows-x64.zip     | mission-control-tools.exe |

  Scenario: The CLI release has its ten outputs in dist
    Then the outputs of version "0.6.0" are "mission-control-linux-x64.tar.gz,mission-control-linux-x64-musl.tar.gz,mission-control-linux-arm64.tar.gz,mission-control-darwin-arm64.tar.gz,mission-control-darwin-x64.tar.gz,mission-control-windows-x64.zip,mission-control-windows-arm64.zip,mission-control.wasm,rego-engine-v0.6.0.wasm,checksums.txt"
    And the dist directory is "dist"

  Scenario: The tools release has binary archives, the design schema and checksums
    Given the tools product
    Then the outputs of version "0.6.0" are "mission-control-tools-linux-x64.tar.gz,mission-control-tools-linux-arm64.tar.gz,mission-control-tools-darwin-arm64.tar.gz,mission-control-tools-darwin-x64.tar.gz,mission-control-tools-windows-x64.zip,moonrockz-design.zip,checksums.txt"
    And the dist directory is "dist-tools"

  Scenario Outline: The engine module has the version of the root moon.mod
    Then the version of the moon.mod line "<line>" is "<version>"

    Examples:
      | line              | version |
      | version = '0.6.0' | 0.6.0   |
      | license = 'MIT'   | none    |

  Scenario Outline: Parse the step and the product
    When I parse the arguments "<args>"
    Then the step and the product are "<result>"

    Examples:
      | args                | result               |
      |                     | BuildAndPack Cli     |
      | tools               | BuildAndPack Tools   |
      | build               | Build Cli            |
      | pack tools          | Pack Tools           |
      | build-binary darwin-x64 | BuildBinary darwin-x64 Cli |
      | build-binary windows-x64 tools | BuildBinary windows-x64 Tools |
      | build-binary windows-arm64 | BuildBinary windows-arm64 Cli |
      | build-binary linux-x86 | unknown target linux-x86 |
      | build-binary        | usage error          |
      | build-wasm          | BuildWasm Cli        |
      | build-wasm tools    | usage error          |
      | build-windows tools | usage error          |
      | pack cli            | usage error          |
      | tools pack          | usage error          |
      | build tools extra   | usage error          |
      | desktop app-files   | AddDesktop app-files |
      | desktop             | usage error          |
      | desktop a tools     | usage error          |
