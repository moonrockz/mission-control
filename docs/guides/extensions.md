---
title: Extensions
summary: Declare a WebAssembly module as an extension of Mission Control, give the permit for the extensions of a project, set the limits of a module, and find the cause of an extension that is unavailable.
order: 10
---
# Extensions

An extension is a WebAssembly module that Mission Control calls. A person can write
it in each language that compiles to WebAssembly. Mission Control loads the module
with [`moonrockz/extism`](https://github.com/moonrockz/extism) and gives it no
capability of the machine: the module reads no file, opens no connection and reads no
variable of the environment. It gets the bytes of a request and gives the bytes of a
reply.

Mission Control loads an extension only when something uses it. A declaration that
nothing uses costs nothing: the program reads no byte of its file.

## Declare an extension

A declaration is a table of the configuration, below `kb.extensions`. The name of the
table is the name of the extension.

```toml
[kb.extensions.team-notes]
file = "extensions/team-notes.wasm"
sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"
memory_mib = 32
deadline_ms = 2000
```

| Key | Value | Default |
| --- | --- | --- |
| `file` | the path of the module file. It is necessary | |
| `sha256` | the SHA-256 digest that the file must have, as 64 lower-case hexadecimal digits | no check |
| `memory_mib` | the most memory of the module, from 1 to 1024 mebibytes | 64 |
| `instructions` | the most instructions of one call, from 1000000 to 20000000000 | 500000000 |
| `deadline_ms` | the most time of one call, from 100 to 300000 milliseconds | 30000 |
| `total_ms` | the most time of the calls of one call port together, from 1000 to 3600000 milliseconds | 120000 |

`mission-control config show` prints each declaration with the file that it comes
from. An unknown key or a wrong value is a problem of the configuration, and the
declaration does not count.

Only a configuration file declares an extension. A variable of the environment
declares none and changes no key of a declaration, and the `index.md` of a bundle
declares none.

## The file of an extension

- A relative `file` starts at the root folder of the project of the configuration
  file, which is the folder from which a rule pack of `kb.use` of the same file
  starts.
- The file is a regular file of at most 67108864 bytes (64 MiB).
- A project declares only a file inside the project. An absolute path, a path with
  `..` that leaves the project, and a link to a file outside the project are refused,
  and the program reads no byte of the file.
- The user file and the system file can name a file at each place of the machine,
  also with an absolute path.

## The permit for the extensions of a project

The engine of an extension runs in the process of Mission Control. It gives the
module no capability, but a module can still use the processor and the memory inside
its limits, and a fault in the engine is a risk for the process. So a repository that
you clone does not load its own modules on your machine.

Mission Control decides this for each declaration:

- A declaration is **trusted** when each of its keys comes from the system file or
  from the user file. Only the owner of the machine writes these files. A trusted
  declaration needs no permit.
- Each other declaration is a declaration **of a project**: a file of the project
  sets one of its keys, or `mission-control.local.toml` or
  `mission-control.user.toml` does. It loads only with the permit.

The permit is the key `extensions.project`. Its values are `allow` and `deny`, and
the default is `deny`. Mission Control reads it only from the user file, from the
system file and from the environment:

```toml
# ~/.config/mission-control/mission-control.toml
[extensions]
project = "allow"
```

```shell
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate
```

The key has no effect in a file of a project, and the command prints a warning for
it. A wrong value is a warning, and the command uses `deny`.

The permit is for the machine, not for one project. With `allow`, each project that
you open loads the modules that it declares. Give it on a machine where you trust
each repository that you open, such as a CI job for one repository.

On other machines, keep `deny` and declare an extension that you reviewed in the user
file, with a name that no file of a project declares. A `sha256` in the user file
makes sure that the module is the one that you reviewed. A table with a key from a
file of a project stays a declaration of the project, also when the user file has
the same table, so the user file cannot make an extension of a project trusted.

A server keeps the permit that the command read when it started the server. A
server in the background that you start with the variable in the environment keeps
`allow` for each workspace that you open later, until `mission-control stop`. A
change of the permit in the user file reaches a server only after you stop it and
start it again. `mission-control serve` prints the warnings of the permit on
standard error; for a server in the background they are in its log.

## The programs that have a host

| Program | Extension host |
| --- | --- |
| The `mission-control` release binaries for Linux, macOS and Windows | yes |
| The server that such a binary starts (`serve`, `web`, `start`) | yes, with the permit that the command read |
| `mission-control` as a WebAssembly program, which `moonx` runs | no |
| The desktop app | no |

A program without a host loads no extension. Each used extension is then unavailable
with the reason "the program has no extension host".

The server reads the declarations of a workspace only from the committed
configuration files of that workspace, and each of them is a declaration of a
project. So an extension of a workspace loads in the server only with the permit.
The server does not read the permit: the command that starts it gives it.

## The limits

Each rule plan loads an extension again, one time for each rule layer that uses it.
A load gives a call port with a new instance of the module, so two rule plans share
no memory of a module.

A call that reaches a limit ends with a failure, and the instance of that call is not
used again. The next call through the call port gets a new instance. After four such
failures, the host stops the call port. The host also stops it when its calls
together reach `total_ms`. A stopped call port calls nothing, and the finding
`extension-stopped` reports the stop one time.

The limit of the instructions does not bound each module: the engine counts an
instruction that fills or copies a range of memory as one instruction. The limit of
the time bounds each call.

## An extension that is unavailable

A rule plan that uses an extension without a call port has the error finding
`extension-unavailable` on the configuration, one for each extension. The finding
gives the reason. The server gives the same reason as a problem of the rule plan.

| Reason | What to do |
| --- | --- |
| no declaration names it | Declare the extension below `kb.extensions`, or correct the name in the place that uses it |
| the program has no extension host | Use a release binary of `mission-control` |
| the file ... of a project declares it, and the user configuration does not have the permit `extensions.project = "allow"` | Give the permit in the user file or in the environment, or declare the extension in the user file |
| the file ... has an absolute path, and the file of an extension that a project declares must be inside the project | Put the module into the project and use a relative path |
| the file ... is outside the project folder ... | Put the module into the project. A link must not go out of the project |
| the file ... is absent | Build the module, or correct `file` |
| the path ... is a folder, not a regular file | Correct `file` |
| the file ... has ... bytes, and the limit is 67108864 bytes | Make the module smaller |
| the declaration has the digest ..., and the file has the digest ... | Build the reviewed module again, or change `sha256` after a review of the new module |
| the module did not load: ... | The text after the colon is the cause from the engine, such as a file that is not a WebAssembly module. Build the module again |

## The contract of a module

The requests and the replies of an extension are in the package
`moonrockz/resource/extension`, and `kits/contract` has its conformance fixtures.
`tests/resource-extism-acceptance` runs the real engine with the small guest modules
of `tests/extension-guests`, which are examples of a module. `mise run
extension:guests` builds them.
