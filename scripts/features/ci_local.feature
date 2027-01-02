Feature: Local CI proxy
  `mise run ci:local` runs the checks of CI on this machine, and optionally in a Linux container. Each check is a
  mise task. The script holds the levels, the coverage table of the jobs of ci-ok and the report.

  # --- Arguments (task 1.1) ---

  Scenario Outline: Usage error
    When the caller passes the arguments "<arguments>"
    Then the arguments are a usage error

    Examples:
      | arguments                             |
      | --level nightly                       |
      | --level                               |
      | --level wave --level full             |
      | --fail-fast --fail-fast               |
      | --report                              |
      | --report --linux                      |
      | --linux-platform linux/amd64          |
      | --linux --linux-platform linux/riscv64 |
      | --verbose                             |
      | --in-container --level wave           |

  Scenario Outline: Request of a host run
    When the caller passes the arguments "<arguments>"
    Then the request is the level <level>, fail-fast <fail_fast> and the Linux run <linux>

    Examples:
      | arguments                                         | level | fail_fast | linux          |
      |                                                   | wave  | false     | none           |
      | --level check --fail-fast                         | check | true      | none           |
      | --linux                                           | wave  | false     | RuntimeDefault |
      | --linux --linux-platform linux/amd64 --level full | full  | false     | LinuxAmd64     |
      | --linux-platform linux/arm64 --linux              | wave  | false     | LinuxArm64     |

  Scenario Outline: Folder of the report path
    Then the report path "<path>" has the folder "<folder>"

    Examples:
      | path                   | folder          |
      | report.json            | none            |
      | out/ci/report.json     | out/ci          |
      | C:/report.json         | none            |
      | C:\ci\report.json      | C:\ci           |
      | D:/runs/report.json    | D:/runs         |
      | /report.json           | none            |
      | /tmp/ci-local/r.json   | /tmp/ci-local   |

  Scenario: Request of the container mode
    When the caller passes the arguments "--in-container"
    Then the request is the container mode

  # --- Levels (tasks 1.2 and 2.2) ---

  Scenario: Wave level
    Then the steps of the level "wave" are:
      """
      mise run lint
      mise run validate
      mise run test
      """

  Scenario: Check level
    Then the steps of the level "check" are:
      """
      mise run lint
      mise run validate
      mise run test
      mise run test:launch
      mise run test:rego-wasm
      mise run test:extension-kits
      mise run test:tutorials
      mise run build
      """

  Scenario: Full level
    Then the steps of the level "full" are:
      """
      mise run lint
      mise run validate
      mise run validate:kb
      mise run build -- native --release
      mise run build -- wasm --release
      mise run build -- wasm-gc --release
      mise run build -- js --release
      mise run test -- native --part suites
      mise run test -- native --part modules
      mise run test -- wasm
      mise run test -- wasm-gc
      mise run test -- js
      mise run test:scripts
      mise run test:browser -- --install --engine chromium
      mise run test:browser -- --install --engine webkit
      mise run test:browser -- --install --engine firefox
      mise run test:rego-wasm
      mise run test:extension-kits
      mise run test:tutorials
      mise run test:launch -- native
      mise run test:launch -- wasm
      mise run build:site -- --main --tree next
      mise run check:site -- --tree next
      mise run test:site -- --tree next
      """

  Scenario: Full level has the check level
    Then each task of the level "check" is the task of a step of the level "full"

  Scenario: Steps that the full level does not run
    Then the full level does not run steps of these jobs:
      | job                         |
      | ci.yml lint                 |
      | ci.yml build                |
      | binaries.yml binary         |
      | ci.yml cross-build          |
      | ci.yml test-browser         |
      | smoke-tests.yml smoke-tests |
      | site-build.yml build        |

  Scenario Outline: Run of all steps
    Given the steps of the wave level end with the exit codes "1 0 0"
    When the steps run with fail-fast <fail_fast>
    Then the results are "<results>"

    Examples:
      | fail_fast | results                   |
      | false     | Failed(1) Passed Passed   |
      | true      | Failed(1) NotRun NotRun   |

  Scenario Outline: Exit code
    Given a native run that passed
    And the container run "<container>"
    Then the exit code is <code>

    Examples:
      | container                 | code |
      | passed                    | 0    |
      | is unavailable            | 0    |
      | failed a step             | 1    |
      | failed in its setup       | 1    |

  # --- Coverage of the jobs of ci-ok (tasks 2.2 and 2.3) ---

  Scenario: The coverage table accounts for each step of the jobs of ci-ok
    Given the workflows and the tasks of the repository
    When the coverage test runs with the table of the script
    Then there is no fault

  Scenario: Multi-line run
    Given the workflow "ci.yml":
      """yaml
      jobs:
        kits:
          steps:
            - name: Test the kits
              run: |
                mise trust
                mise run test:extension-kits
        ci-ok:
          needs: [kits]
      """
    And the coverage table:
      | workflow | job  | step          | use   | steps               |
      | ci.yml   | kits | Test the kits | check | test:extension-kits |
    When the coverage test runs
    Then there is no fault

  Scenario: Line that goes on in the next line
    Given the workflow "ci.yml":
      """yaml
      jobs:
        build:
          steps:
            - name: Build native
              run: |
                mise run build -- \
                  native --release
        ci-ok:
          needs: build
      """
    And the coverage table:
      | workflow | job   | step         | use   | steps                     |
      | ci.yml   | build | Build native | check | build -- native --release |
    When the coverage test runs
    Then there is no fault

  Scenario: Command that is not a mise task
    Given the workflow "ci.yml":
      """yaml
      jobs:
        kits:
          steps:
            - name: Test the kits
              run: |
                mise run test:extension-kits
                echo ready
        ci-ok:
          needs: [kits]
      """
    And the coverage table:
      | workflow | job  | step          | use   | steps               |
      | ci.yml   | kits | Test the kits | check | test:extension-kits |
    When the coverage test runs
    Then a fault names "echo ready"

  Scenario: Step without an entry
    Given the workflow "ci.yml":
      """yaml
      jobs:
        test-docs:
          steps:
            - name: Test the docs
              run: mise run test:docs
        ci-ok:
          needs: [test-docs]
      """
    When the coverage test runs
    Then a fault names 'ci.yml/test-docs: the step "Test the docs" has no entry'

  Scenario: Entry without a step
    Given the workflow "ci.yml":
      """yaml
      jobs:
        lint:
          steps:
            - name: Lint
              run: mise run lint
        ci-ok:
          needs: [lint]
      """
    And the coverage table:
      | workflow | job  | step     | use   | steps    |
      | ci.yml   | lint | Lint     | check | lint     |
      | ci.yml   | lint | Validate | check | validate |
    When the coverage test runs
    Then a fault names 'the entry "Validate" has no step'

  Scenario: Check step that the workflow does not run
    Given the workflow "ci.yml":
      """yaml
      jobs:
        lint:
          steps:
            - name: Lint
              run: mise run lint
        ci-ok:
          needs: [lint]
      """
    And the coverage table:
      | workflow | job  | step | use   | steps          |
      | ci.yml   | lint | Lint | check | lint; validate |
    When the coverage test runs
    Then a fault names 'has "mise run validate", which the step does not run'

  Scenario: Script of a mise task in a called workflow
    Given the workflow "ci.yml":
      """yaml
      jobs:
        smoke-tests:
          uses: ./.github/workflows/smoke.yml
        ci-ok:
          needs: [smoke-tests]
      """
    And the workflow "smoke.yml":
      """yaml
      jobs:
        test-launch:
          steps:
            - name: Checkout code
              uses: actions/checkout@v6
            - name: Update the registry
              run: moon update
            - name: Run the launch scenarios
              run: moonx scripts/test-launch.mbtx native
      """
    And the task "test:launch" runs "moonx scripts/test-launch.mbtx"
    And the coverage table:
      | workflow  | job         | step                     | use   | steps                 |
      | smoke.yml | test-launch | Checkout code            | setup |                       |
      | smoke.yml | test-launch | Update the registry      | setup |                       |
      | smoke.yml | test-launch | Run the launch scenarios | check | test:launch -- native |
    When the coverage test runs
    Then there is no fault

  Scenario: Job of ci-ok that calls an outside workflow
    Given the workflow "ci.yml":
      """yaml
      jobs:
        scan:
          uses: example/workflows/.github/workflows/scan.yml@v1
        ci-ok:
          needs: [scan]
      """
    When the coverage test runs
    Then a fault names "ci.yml/scan calls the outside workflow example/workflows/.github/workflows/scan.yml@v1"

  Scenario: Job of a called workflow without a list of steps
    Given the workflow "ci.yml":
      """yaml
      jobs:
        smoke-tests:
          uses: ./.github/workflows/smoke.yml
        ci-ok:
          needs: [smoke-tests]
      """
    And the workflow "smoke.yml":
      """yaml
      jobs:
        nested:
          uses: ./.github/workflows/other.yml
      """
    When the coverage test runs
    Then a fault names "smoke.yml/nested has no list of steps"

  Scenario: Setup step with a command that is not a setup command
    Given the workflow "ci.yml":
      """yaml
      jobs:
        lint:
          steps:
            - name: Prepare
              run: npm install
        ci-ok:
          needs: [lint]
      """
    And the coverage table:
      | workflow | job  | step    | use   | steps |
      | ci.yml   | lint | Prepare | setup |       |
    When the coverage test runs
    Then a fault names "npm install"

  Scenario: Same mise version as CI
    Given the workflows and the tasks of the repository
    Then the Dockerfile and the CI setup action install the same mise version

  Scenario: Container user, init process and processors as on a GitHub runner
    Given the workflows and the tasks of the repository
    Then the container runs as a user that is not root, under an init process, on 4 processors

  Scenario Outline: User of a Dockerfile
    Then the user of the Dockerfile line "<line>" is root: <root>

    Examples:
      | line             | root |
      | USER runner      | no   |
      | user runner      | no   |
      | USER 1001:1001   | no   |
      | USER root        | yes  |
      | user root:runner | yes  |
      | USER 0           | yes  |
      | USER 0:0         | yes  |
      | RUN true         | yes  |

  Scenario: Multi-stage Dockerfile resets user on FROM
    Then the user of the Dockerfile is root: yes:
      """dockerfile
      FROM ubuntu:24.04 AS build
      USER runner
      from ubuntu:24.04
      RUN true
      """

  Scenario Outline: Service of the Compose file
    Then the Compose service with init '<init>' and cpuset '<cpuset>' has the faults '<faults>'

    Examples:
      | init  | cpuset | faults                                                                                 |
      | true  | 0-3    | none                                                                                   |
      | false | 0-3    | the service ci-local has no `init: true`                                               |
      | true  | 0-11   | the service ci-local has no `cpuset: "0-3"`                                            |
      | none  | none   | the service ci-local has no `init: true`; the service ci-local has no `cpuset: "0-3"` |

  Scenario: Compose service accepts single-quoted cpuset
    Then the Compose file has the faults 'none':
      """yaml
      services:
        ci-local:
          init: true
          cpuset: '0-3'
      """

  Scenario Outline: Compose service rejects root user override
    Then the Compose file has the faults '<fault>':
      """yaml
      services:
        ci-local:
          init: true
          cpuset: "0-3"
          user: <user>
      """

    Examples:
      | user        | fault                                                  |
      | root        | the service ci-local overrides user to root (root)     |
      | "root:root" | the service ci-local overrides user to root (root:root) |
      | "0"         | the service ci-local overrides user to root (0)        |
      | "0:0"       | the service ci-local overrides user to root (0:0)      |
      | 0           | the service ci-local overrides user to root (0)        |
      | "1001:1001" | none                                                   |

  # --- Platform (task 1.3) ---

  Scenario Outline: Platform on Windows
    When the platform probe on Windows finds "<architecture>" and "<identifier>"
    Then the program architecture is <program> and the machine architecture is <machine>

    Examples:
      | architecture | identifier                                                          | program | machine |
      | AMD64        | ARMv8 (64-bit) Family 8 Model 1 Revision 201, Qualcomm Technologies Inc | X64     | Arm64   |
      | ARM64        | ARMv8 (64-bit) Family 8 Model 1 Revision 201, Qualcomm Technologies Inc | Arm64   | Arm64   |
      | AMD64        | Intel64 Family 6 Model 154 Stepping 3, GenuineIntel                 | X64     | X64     |
      | AMD64        | AMD64 Family 25 Model 33 Stepping 2, AuthenticAMD                   | X64     | X64     |
      | x86          | Something else                                                      | Unknown | Unknown |

  Scenario Outline: Platform on Linux
    When the platform probe on Linux finds "<uname>"
    Then the program architecture is <program> and the machine architecture is <machine>

    Examples:
      | uname   | program | machine |
      | x86_64  | X64     | X64     |
      | aarch64 | Arm64   | Arm64   |
      | riscv64 | Unknown | Unknown |

  Scenario Outline: Platform on macOS
    When the platform probe on macOS finds "<uname>" and "<flag>"
    Then the program architecture is <program> and the machine architecture is <machine>

    Examples:
      | uname  | flag | program | machine |
      | arm64  | 1    | Arm64   | Arm64   |
      | x86_64 | 1    | X64     | Arm64   |
      | x86_64 | 0    | X64     | X64     |
      | arm64  |      | Arm64   | Unknown |

  # --- Environment (task 1.4) ---

  Scenario: Git variables of a hook
    Given the environment has "GIT_DIR" with "/repo/.git"
    And the environment has "PATH" with "/usr/bin"
    When the names "GIT_DIR GIT_INDEX_FILE" leave the environment
    Then the environment has no "GIT_DIR"
    And the environment has "PATH" with "/usr/bin"

  # --- Report (task 1.5) ---

  Scenario: JSON form of a report
    Given the example report
    Then the JSON form of the report is:
      """json
      {
        "format": 1,
        "commit": "3f9a1c2d4e5b6f708192a3b4c5d6e7f809102132",
        "local_changes": true,
        "level": "Full",
        "runs": [
          {
            "place": "Native",
            "outcome": {
              "Completed": {
                "os": "Windows",
                "program_arch": "X64",
                "machine_arch": "Arm64",
                "steps": [
                  {
                    "task": "lint",
                    "args": [],
                    "result": "Passed",
                    "seconds": 38
                  },
                  {
                    "task": "test",
                    "args": [
                      "native"
                    ],
                    "result": {
                      "Failed": {
                        "exit_code": 1
                      }
                    },
                    "seconds": 611
                  },
                  {
                    "task": "build",
                    "args": [],
                    "result": "NotRun",
                    "seconds": 0
                  }
                ]
              }
            }
          },
          {
            "place": {
              "Container": {
                "platform": "LinuxAmd64"
              }
            },
            "outcome": {
              "Unavailable": {
                "reason": "NoDockerCommand"
              }
            }
          },
          {
            "place": {
              "Container": {
                "platform": "RuntimeDefault"
              }
            },
            "outcome": {
              "SetupFailed": {
                "exit_code": 17
              }
            }
          }
        ],
        "not_run": [
          {
            "workflow": "ci.yml",
            "job": "cross-build",
            "step": "Upload dist/",
            "reason": "It needs the binaries."
          }
        ]
      }
      """

  Scenario: Round trip of the JSON form
    Given the example report
    Then the JSON form of the report reads back as the same report

  Scenario: Text form of a report
    Given the example report
    Then the text form of the report is:
      """
      ci:local full  commit 3f9a1c2d4e5b  working tree has local changes
      run native  Windows  programs x64  machine arm64  failed
        passed  mise run lint  38 s
        failed (exit code 1)  mise run test -- native  611 s
        not run  mise run build
      run container linux/amd64  unavailable: docker is not on the path
      run container default platform  setup failed: docker compose exited with code 17 and the container wrote no report
      not run  ci.yml cross-build (1 step): It needs the binaries.
      ci-ok stays the gate of a merge.
      result failed
      """

  Scenario: Report of the container
    Given the container wrote a report with a completed run on Linux with the programs Arm64
    When the host reads it for the platform "LinuxAmd64" on a machine Arm64
    Then the run is in the container "LinuxAmd64" with the programs Arm64 and the machine Arm64

  # --- Container (tasks 3.3 and 3.4) ---

  Scenario Outline: Reason of an unavailable runtime
    When the probes of docker end with "<version>", "<compose>" and "<info>"
    Then the reason is "<reason>"

    Examples:
      | version  | compose  | info          | reason                                                              |
      | missing  | missing  | missing       | docker is not on the path                                           |
      | timeout  | timeout  | timeout       | the probe `docker version` did not end in its time limit            |
      | ok       | exit 1   | missing       | Docker Compose v2 is not installed (docker compose version failed)  |
      | ok       | ok       | exit 1 down   | the container engine does not answer: down                          |
      | ok       | ok       | ok windows 12 | the container engine runs windows containers, not Linux containers  |
      | ok       | ok       | timeout       | the probe `docker info` did not end in its time limit               |
      | ok       | ok       | ok linux 2    | the container engine has 2 processors, and the container needs 4, as a GitHub runner has |
      | ok       | ok       | ok linux      | the container engine gave no number of processors, and the container needs 4 |
      | ok       | ok       | ok linux 4    | none                                                                |
      | ok       | ok       | ok linux 12   | none                                                                |

  Scenario Outline: JSON form of too few processors
    Then the reason of too few processors "<count>" reads back from its JSON form

    Examples:
      | count |
      | 2     |
      | none  |

  Scenario Outline: Rights of the report folders
    Then the report folders on <os> have the rights "<rights>"

    Examples:
      | os      | rights    |
      | Windows | none      |
      | Linux   | 700 1777  |
      | MacOS   | 700 1777  |

  Scenario: Call of Docker Compose
    When the host prepares the container run for "LinuxAmd64" with fail-fast true
    Then the docker arguments are "compose -f .config/ci-local/compose.yaml run --rm --build ci-local"
    And the value "DOCKER_DEFAULT_PLATFORM" is "linux/amd64"
    And the value "CI_LOCAL_FAIL_FAST" is "true"
    And the value "CI_LOCAL_LEVEL" is "wave"

  Scenario: Call of Docker Compose on the platform of the runtime
    When the host prepares the container run for "RuntimeDefault" with fail-fast false
    Then the value "DOCKER_DEFAULT_PLATFORM" is not set
    And the value "CI_LOCAL_FAIL_FAST" is "false"

  Scenario: Commands of the container mode
    Then the commands of the container mode for the commit "abc123" at the level "full" with fail-fast true are:
      """
      / git clone --no-checkout --no-hardlinks /source.git /work
      /work git checkout --detach abc123
      /work mise trust
      /work mise run ci:local -- --level full --fail-fast --report /report/linux.json
      """

  Scenario: Global Git config is scoped to git clone only
    Then the Git config environment of the container mode with home "/root" is:
      """
      git clone GIT_CONFIG_GLOBAL=/root/.ci-local.gitconfig GIT_CONFIG_NOSYSTEM=1
      git checkout GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
      mise trust GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
      mise run GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
      """

  Scenario: Programs of the script
    Then the programs of the script are "mise git docker uname sysctl"
