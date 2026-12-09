# resource/extension-host Specification

## Purpose

The extension host loads the WebAssembly module of an extension and runs its calls. It is the boundary between Mission Control and the code of a team: a module gets the bytes of a request and gives the bytes of a reply, and it gets nothing else of the machine. This capability states which programs have a host, what a module cannot do, the limits of a call, and what a caller gets when a module does not load or a call fails.

The examples use the extension `team-notes` of the capability `resource/extensions`, with its module in the file `extensions/team-notes.wasm`.

## Requirements

### Requirement: Host contract
The library SHALL define an open contract for an extension host. A caller SHALL give the name of an extension, the bytes of its module, an optional digest and the limits, and SHALL get the answer that the extension is loaded, with its call port, or the answer that it is unavailable, with a reason. A host SHALL raise no error for a module that it cannot load.

#### Scenario: Host in a different module
- **WHEN** a module outside `moonrockz/resource` implements the contract with a value that gives a fixed call port for each module
- **THEN** a caller gets a loaded extension through that value with no change to `moonrockz/resource`

### Requirement: Programs that have a host
The native release form of the `mission-control` command SHALL have an extension host, and a server that this form starts SHALL use that host. The wasm form of the `mission-control` command and the desktop shell SHALL have no extension host.

#### Scenario: Native form
- **WHEN** a user has the permit for the extensions of a project and runs the native release form of the command in a project that uses `team-notes`
- **THEN** the command loads `extensions/team-notes.wasm`

#### Scenario: Wasm form
- **WHEN** a user runs the wasm form of the command in the same project
- **THEN** the command reads no content of `extensions/team-notes.wasm` and reports that `team-notes` is unavailable because the program has no host

### Requirement: Program without a host
WHERE a program has no extension host, the library SHALL give each declared extension the answer unavailable, with the reason that the program has no host, and the program SHALL read no extension file.

#### Scenario: Two declarations
- **WHEN** a program without a host has the declarations of `team-notes` and `team-score`
- **THEN** each of the two extensions is unavailable because the program has no host

### Requirement: Digest of a module
WHERE a declaration has a digest, the host SHALL compare it with the SHA-256 digest of the bytes of the module. IF the two digests are different, THEN the host SHALL NOT load the module and SHALL give the reason of a different digest, with the two digests.

#### Scenario: Changed module
- **WHEN** the declaration of `team-notes` has the digest of a module, and one byte of the file changes
- **THEN** the extension is unavailable, and the reason names the digest of the declaration and the digest of the file

#### Scenario: Declaration without a digest
- **WHEN** the declaration of `team-notes` has no digest
- **THEN** the host loads the module

### Requirement: Module that does not load
IF the bytes of a module are more than 67108864 bytes, are not a valid WebAssembly module, import a function that the host does not give, or fail in their start, THEN the host SHALL NOT load the module and SHALL give the reason that the load failed, with the cause.

#### Scenario: File that is not a module
- **WHEN** the file of `team-notes` has the text `hello`
- **THEN** the extension is unavailable, and the reason says that the bytes are not a WebAssembly module

#### Scenario: Import that the host does not give
- **WHEN** a module imports the function `launch` of the module `env`
- **THEN** the extension is unavailable, and the reason names `env` and `launch`

### Requirement: No capability of the machine
The host SHALL give an extension no file, no folder, no environment variable, no program argument, no network connection, no configuration value and no variable that stays in the host. The host SHALL discard each log line of an extension and each byte that an extension writes to standard output or to standard error. IF an extension asks for a network request, THEN the host SHALL stop the call and SHALL report the call error of a refused capability.

#### Scenario: File of the machine
- **WHEN** a guest tries to open the file `/etc/passwd` and the file `C:\Windows\win.ini`
- **THEN** each open fails in the guest, and the guest gets no byte of a file

#### Scenario: Environment
- **WHEN** a guest asks for its environment variables and its arguments, and the program has the variable `HOME`
- **THEN** the guest gets no variable and no argument

#### Scenario: Network request
- **WHEN** a guest asks the host for an HTTP request to `https://example.com`
- **THEN** the host sends no request, and the call ends with the call error of a refused capability

#### Scenario: Output of a guest
- **WHEN** a guest writes 10 MiB to standard output and then gives a valid reply
- **THEN** the caller gets the reply, and the program writes no byte of the guest to its own standard output

### Requirement: Fixed clock and fixed random bytes
The host SHALL give an extension a clock that is fixed at the Unix epoch, and SHALL give an extension the same random bytes for the same requests in each run of each program.

#### Scenario: Time in two runs
- **WHEN** a guest reads the time in two runs of the command at different instants
- **THEN** the guest reads the Unix epoch in the two runs

#### Scenario: Random bytes in two runs
- **WHEN** a guest asks for 16 random bytes as its first request for random bytes in two runs of the command
- **THEN** the guest gets equal bytes in the two runs

### Requirement: Limits of a call
The host SHALL run each call with a limit for the memory of the extension, a limit for the instructions of the call and a limit for the time of the call. IF a call reaches a limit, THEN the host SHALL stop the call and SHALL report the call error of that limit.

#### Scenario: Loop without an end
- **WHEN** a guest runs a loop without an end, with the limit of 50000000 instructions
- **THEN** the call ends with the call error of the instruction limit

#### Scenario: Memory
- **WHEN** a guest allocates memory without an end, with the limit of 16 MiB
- **THEN** the call ends with the call error of the memory limit

#### Scenario: Time
- **WHEN** a guest runs a loop without an end, with the limit of 20000000000 instructions and the limit of 200 milliseconds
- **THEN** the call ends with the call error of the time limit

#### Scenario: Loop of instructions that fill memory
- **WHEN** a guest fills 64 MiB of its memory again and again, with instructions that each fill a range of memory in one step, with the limit of 50000000 instructions and the limit of 3000 milliseconds
- **THEN** the call ends with the call error of the time limit or of the instruction limit in less than 5000 milliseconds

### Requirement: Memory limits of a call
The host SHALL report a call that reaches the limit of the memory of the extension with the memory cause of the guest. The host SHALL report a request or a reply that is too large for the fixed memory of the transfer with the memory cause of the transfer.

#### Scenario: Request above the memory of the transfer
- **WHEN** a caller gives a request of 40 MiB to an extension with a limit of 128 MiB of memory
- **THEN** the call ends with the memory cause of the transfer, and the error names the fixed limit

### Requirement: Total time of a call port
The host SHALL add the time of each call through one call port. IF this total reaches the limit for the total time, THEN the host SHALL stop the call port with the reason of the total time. The host SHALL use 120000 milliseconds for a declaration that gives no such limit, and the library SHALL accept a limit only from 1000 to 3600000 milliseconds.

#### Scenario: Slow guest
- **WHEN** each call of a guest takes 300 milliseconds and gives a valid reply, the limit for the total time is 1000 milliseconds, and a caller makes ten calls through one call port
- **THEN** the host calls the guest at most four times, and each later call ends with the stop cause and the reason of the total time

### Requirement: Default limits and accepted limits
The host SHALL use 64 MiB of memory, 4000000000 instructions and 60000 milliseconds for a declaration that gives no limit. The library SHALL accept a limit only from 1 MiB to 1024 MiB of memory, from 1000000 to 20000000000 instructions and from 100 to 300000 milliseconds. IF a value is outside its range, THEN the library SHALL raise a typed error that names the limit and the value.

#### Scenario: Declaration with one limit
- **WHEN** a declaration has only the memory limit of 128 MiB
- **THEN** the host runs each call with 128 MiB of memory, 4000000000 instructions and 60000 milliseconds

#### Scenario: Limit outside its range
- **WHEN** a caller makes the memory limit of 4096 MiB and the time limit of 5 milliseconds
- **THEN** the library raises a typed error for each value

### Requirement: Limit that the engine does not enforce
IF the engine of the host does not enforce the limit of memory, the limit of instructions or the limit of time, THEN the host SHALL NOT load an extension and SHALL give the reason that the load failed, with the name of that limit.

#### Scenario: Engine without an instruction limit
- **WHEN** the engine reports that it does not enforce the limit of instructions
- **THEN** each extension is unavailable, and the reason names the instruction limit

### Requirement: Instance of a load
WHEN a caller loads an extension, the host SHALL make a new instance of the module. The host SHALL use an instance only for the calls through the call port of that load, and SHALL NOT use it for a different load.

#### Scenario: Two loads of one module
- **WHEN** a caller loads a module two times, the guest counts its calls in its memory, and the caller makes three calls through the first call port and then one call through the second call port
- **THEN** the guest of the second call port counts one call

### Requirement: Instance after a failed call
IF a call ends with a limit, with a refused capability or with a failure of the engine, THEN the host SHALL NOT use that instance for a later call, and SHALL make a new instance for the next call through that call port. The host SHALL keep the instance after a call that ends with an error of the guest.

#### Scenario: Call after a trap
- **WHEN** one call of a guest ends with a trap, and the caller makes a valid call through the same call port
- **THEN** the caller gets the reply of the second call

#### Scenario: Call after an error of the guest
- **WHEN** a guest counts its calls in its memory, the second call ends with an error that the guest reports, and the caller makes a third call
- **THEN** the guest counts three calls

### Requirement: Stop after four failed calls
IF four calls through one call port end with a limit, with a refused capability or with a failure of the engine, THEN the host SHALL stop the call port with the reason of the failed calls, and SHALL make no new instance for it.

#### Scenario: Guest that fails in each call
- **WHEN** each call of a guest reaches the instruction limit, and a caller makes ten calls through one call port
- **THEN** the host calls the guest four times, the first four calls end with the call error of the instruction limit, and each of the other six calls ends with the stop cause and the reason of the failed calls

### Requirement: Stopped call port
WHILE a call port is stopped, the host SHALL end each call through it with the stop cause and the reason of the stop, with no call of the guest, and the call port SHALL answer the question for its stop with that reason.

#### Scenario: Question after a stop
- **WHEN** a host stopped a call port for the reason of the failed calls, and the caller asks the question for its stop
- **THEN** the answer is the reason of the failed calls

#### Scenario: Port that is not stopped
- **WHEN** three calls through a call port ended with the instruction limit, and the caller asks the question for its stop
- **THEN** the answer is that the port is not stopped

### Requirement: Errors of a call
The host SHALL report an error that a guest reports as the call error of a guest error, with the message of the guest. The host SHALL report an export that the module does not have as the call error that names the export. The host SHALL report a trap and each other failure of the engine as the call error of an engine failure, with the cause.

#### Scenario: Error that the guest reports
- **WHEN** the guest of `team-notes` reports the error `line 3: no heading` for a request
- **THEN** the call error has the cause of a guest error and the message `line 3: no heading`

#### Scenario: Export that the module does not have
- **WHEN** a caller calls the export `outline_v1` of a module that has only the export `classify_v1`
- **THEN** the call error names `outline_v1`

#### Scenario: Index outside an array
- **WHEN** a guest reads the fourth element of an empty array
- **THEN** the call error has the cause of an engine failure
