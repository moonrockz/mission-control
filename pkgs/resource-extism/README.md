# moonrockz/resource-extism

The extension host of Mission Control for the native target. It loads the WebAssembly module of an extension with [`moonrockz/extism`](https://github.com/moonrockz/extism) and runs its calls inside limits.

The contract of a host is in `moonrockz/resource/extension`: the trait `ExtensionHost`, the value `ExtensionModule`, the limits `HostLimits` and the call port `ExtensionPort`. This module implements that contract. It is a separate module because the engine is C code, and each pure module of Mission Control stays pure. A program that wants no engine does not import it.

```mbt nocheck
let host : &@extension.ExtensionHost = @resource_extism.ExtismHost()
let state = host.load(@extension.ExtensionModule(name, bytes, digest~, limits~))
match state {
  Loaded(port) => port.call(@extension.ExportName::outline(), request)
  Unavailable(reason) => ...
}
```

## What a module gets

A module gets the bytes of a request and gives the bytes of a reply. It gets nothing else of the machine.

| Capability | Setting of the host |
| --- | --- |
| Files, folders, arguments, environment | A WASI sandbox with no folder, no argument and no variable. |
| Standard output and standard error | Discarded. |
| Network | Refused. A request ends the call with the cause `Denied`. |
| Configuration values, variables of the host, log lines | Empty, empty and discarded. |
| Host functions | None. A module that imports one does not load. |
| Clock | Fixed at the Unix epoch. |
| Random bytes | From a fixed seed, which starts again for each instance. |

## Load

`load` raises no error. It gives `Unavailable` with a reason in each of these cases:

- The module has more than 67108864 bytes.
- The declaration has a SHA-256 digest, and the digest of the bytes is different. The reason has the two digests.
- The engine does not enforce the limit of memory, of instructions or of time.
- The bytes are not a valid WebAssembly module, the module imports a function that the host does not give, or its start fails.

## Limits

| Limit | Default | Cause of the call error |
| --- | --- | --- |
| Memory of the guest | 64 MiB | `MemoryLimit(GuestMemory)` |
| Memory of the request and the reply | 32 MiB, fixed | `MemoryLimit(TransferMemory)` |
| Instructions of one call | 4000000000 | `InstructionLimit` |
| Time of one call | 60000 ms | `TimeLimit` |
| Total time of the calls of one call port | 120000 ms | `Stopped(TotalTime)` for each later call |

The engine counts an instruction that fills or copies a range of memory as one instruction. For a guest that runs such instructions in a loop, the time limit is the bound, and it depends on the machine.

## Call port

Each load makes one instance of the module and one call port.

- An error that the guest reports (`Guest`) and a missing export (`NoExport`) leave the instance as it is.
- A limit, a refused capability and a failure of the engine end the instance. The next call through the port gets a new instance.
- After four such calls the host stops the port. A stopped port calls nothing: each call ends with `Stopped`, and `stop_reason` gives the reason.

## Tests

The suite `tests/resource-extism-acceptance` runs the scenarios of the capability `resource/extension-host` with the real engine. Its guests are the MoonBit packages of `tests/extension-guests`. `mise run extension:guests` builds them and writes their modules into the generated file of the suite, and `mise run validate` fails when that file is old.

```shell
mise exec -- moon test tests/resource-extism-acceptance --target native
```
