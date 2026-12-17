# Design

## Context

Sam owns a personal instance. Lee needs a separate Account on a new shared instance on that computer. Today the private file in `pkgs/server/setup.mbt` holds one Account ID, one setup projection, GitHub history and store references. A directory can contain many Individuals. A profile can come from the host. None of those facts authenticates Lee.

The server in `pkgs/server/login.mbt` recognizes a program secret or a cookie and view key. The site in `pkgs/server/site.mbt` also serves tools, a hub, streams, greetings and a private GitHub endpoint. It can send data before a user runs a command. Guarding only the Account menu would leave those paths open.

## Goals / Non-Goals

**Goals**

Preserve Sam's offline launch. Let Lee join, sign in, see permitted work and sign out in the browser or CLI. Keep each session tied to one instance and one actor. See the [proposal](proposal.md) and [tasks](tasks.md).

**Non-goals**

The server still listens only on loopback. The owner tracks access from other computers in [#255](https://github.com/moonrockz/mission-control/issues/255). This wave creates new shared instances only. It does not convert existing ones, provide repository credentials, change comment attribution or implement wave 3 administration.

## Decisions

### ACC-1. Separate access from directory data

A User is a person using Mission Control, including before sign-in. Opening an invitation makes Lee a User even before an Account exists. An Individual can appear in a directory without ever using the app. A service can be a Principal without being a User. Use this human role in the [journeys and roadmap](mockups/journeys.md). It creates no extra person record and grants no permissions.

Keep the dictionary meanings of Account, Individual, Principal, verified external identity and default persona. An Account has a stable ID in one instance. Personal or shared describes that instance. Local or linked describes the presence of verified external identities. A linked user can also have a local password. A Principal identifies the actor when evaluating access.

Use distinct parsed IDs for instance, Account, invitation and session. Use a provider and exact subject ID as the unique external key. Keep the last revision after unlink. Bind a directory association to an immutable record reference and revision. Preserve the existing visible party key and relationships. Never use a name, login or email to guess the association. A personal owner may confirm their existing record. A shared user can claim an existing Individual only through a reviewed invitation bound to that record. Ordinary shared registration creates an unassociated Account or a distinct new Individual.

Define Invitation as an offer to join one instance. A directory entry describes a person and an assignment describes work. Neither carries this offer. Add the term to the dictionary and intrinsic Knowledge. Include declared subtypes in invitation queries using the existing RDF type relation. A workspace description has no redemption value. Keep real invitations and all authentication records outside indexed content.

Each document in a Knowledge reply has its declared type and the label of the built-in type that it extends, as [declared types](../../specs/resource/declared-types/spec.md) require. The type filter and the search use both names. This applies to every built-in type, so an Enterprise Suite is also in the list of Product Suites. `Invitation` is a reserved name: a workspace cannot declare a different class with that label. The account service has no operation that takes a document.

#### Account records

The pure package `pkgs/server/accounts` holds the records and their transitions. It does no I/O and reads no clock. The stored envelope and the wire types stay separate.

- One map gives each login or GitHub subject its one current binding, so two Accounts cannot hold it. Each change of a key advances its generation. The entry stays after removal, so an old review, approval or session cannot match a key that was removed and linked again.
- A review keeps the instance, the policy revision and the generation that the user saw. The commit compares them with the latest records under the writer lock, then checks that each affected Account keeps a permitted way in.
- Only the Account that reviewed a change can commit it. If a different user signs in on the same client before the confirmation, the review is stale.
- An invitation keeps the generation of its method from the issue. An offered method and an offered Individual are free, and no other offer names them, until the offer closes.
- Each saved change first closes the offers whose deadline has passed. A closed offer stays closed when the computer clock moves back. If the clock was wrong and jumped forward, the administrator issues the invitation again. The records keep no latest time, because one wrong jump would then refuse every later invitation.
- An Account keeps the Individual with the revision that its user confirmed.
- A sign-in attempt keeps the records from its start. The server learns the GitHub subject only after approval, so it then compares the generation of that subject at both moments.
- A local login has 1 to 64 ASCII letters, digits, `.`, `_` or `-`, starts with a letter or a digit and ignores case. Other alphabets are refused because some letters look the same. An email address is not a login, because nothing here verifies one.
- Every refused acceptance gives one error. An unverified person cannot learn which term was wrong.
- The browser session that admits a view keeps its name. The record of a signed-in user is a user session. [User sessions](#user-sessions) gives its time limits. Registration without an invitation comes with task 4.3.

#### History of an instance

Each change of the records adds one event with the time, the actor, the action and the result, in the same value as the change. The actions are: an invitation issued, withdrawn or accepted, a registration, a change of who can register, a change of the access policy, and a change of a method. An event names the ID of an invitation and never a login, a password, an invitation value, a session or a reply of a provider.

- A refused change of a method leaves an event with the result `Refused`, so that a user of two clients finds out why a method is still there. A repeat by the same user adds nothing. Every other refused request has no event, because a person without an Account could fill the file. Task 3.1 writes the refusal when the server protects the last method.
- An invitation that expires has no actor, so its state shows it and no event does.
- The events, the Accounts and the invitations must tell one story, or the file is refused. Each Account after the one of the owner has exactly one event that made it, and it has the Individual of its invitation or none. Each invitation has the one event of its issue by its issuer, and then the one event of its end. Each Individual of an invitation is in the directory.
- A right is a fact that no other record repeats. The reader therefore checks only that its Account exists. Wave 3 adds the changes that give and remove a right.
- The upgrade of an older file adds no event, because the records do not know the true times. The GitHub links keep their own earlier history in the profile.
- Only an Account with the right to manage registration can change the access policy of a shared instance, and only one with the right to manage invitations can withdraw an invitation.

#### Stored envelope

Version 4 of `setup.json` has three parts. `instance` holds the account records. `directory` holds the products, the parties and the permanent references of the Individuals that an Account or an invitation names. `profiles` holds the password verifiers, the persona, the skipped steps, the last project, the GitHub links, their history and the credential references of each Account. A case with a value is an object with the case name as its one key, such as `{"GitHub":"7"}`.

- The first saved change writes version 4. The removal of a credential that waits for cleanup is such a change, and a start of the server does this work. A read never writes. The server first saves the exact older file as `setup.before-version-4.json`, and it refuses the change when it cannot save that copy.
- The upgrade repeats the link history on new records. Each subject therefore starts at the number of its changes, and a link from before the history counts as one change. A removed subject keeps its position. No upgraded link can sign in. The instance ID comes from the private, random Account ID, so a review of an older file still agrees at the confirmation.
- The parser accepts a file only when all its facts agree. An inconsistent file never becomes an instance, and the server leaves it unchanged.
- A new field needs a new version. The reader refuses a file with a field that it does not know, because its next save would lose that fact.
- This server refuses a file whose policy requires sign-in, because it cannot enforce that policy yet. Tasks 3.1 and 4.1 remove this refusal for their modes.
- A changed relationship advances the version of the Individual that it touches. A new title of a linked product does not.
- An earlier release refuses version 4 and leaves the file unchanged. A trial with the released program 0.18.0 showed this.

#### Password verifier

`pkgs/server/passwords` holds the rules of a password, its stored verifier, the port of the hash function and the limits of attempts. It has no I/O and runs on all four targets.

- The hash function is Argon2id of `moonbitstack/mooncrypt` 0.5.4. It gives the RFC 9106 vectors. A trial compared 300 random inputs and the cost below with OpenSSL 3 on each target, and every result was equal. One check takes about 70 ms on native and 140 ms on Wasm on the Windows ARM64 test computer.
- The library has one maintainer, and we know of no independent security audit. The port keeps it replaceable. The server probes the function against a known OpenSSL result before it offers password sign-in. A missing or wrong function refuses each password.
- The cost is 19 MiB, two passes and one lane. The stored text names the cost, and the parser accepts only a known cost. A damaged file cannot ask for more memory or a weaker check.
- A new password has at least 15 characters and at most 1024 bytes in Unicode form NFC. NIST SP 800-63B-4 names this form. The weak list is the 329 entries with 15 or more characters of the NCSC list of common passwords, as digests. Repeats, counts and passwords that are mostly the login are also refused. These checks ignore capitals and wide letters of each alphabet, and the verifier does not.
- The server counts an attempt before its check. After five attempts without a success, a login or a client waits 1 second, then twice as long each time, up to 60 seconds. The instance permits 60 attempts in a minute. The limits are in memory, so a restart clears them.
- Another person can renew the wait of a login with one wrong password each minute. A client that gave the correct password before waits only for its own wrong attempts, so it stays usable. A new client of the same user can wait until the wrong attempts stop. The user can then use GitHub, or the operator can restart the server. The server never disables a login after a number of failures, because that would lock its user out for longer.
- These limits count clients, so a new client identifier must cost one verified launch. Task 3.1 issues the identifiers.
- An unknown login does the same work as a known one, and its attempts count in the same way. A wrong login, a wrong password and a disabled method give one text.
- The hash function runs without a pause on the one thread of the server, so two checks never run together. A new password counts as an attempt, because it is the same work.
- The verifier is in the profile of its Account in `setup.json`, and the login is a method of that Account. The parser refuses a file that has one without the other. One replacement saves both, so an interrupted change keeps the earlier password.
- The server operations set, remove and check a password. No client can call them yet. Tasks 5.1 and 5.2 add the commands and the pages.
- The CLI reads a password only from a native interactive terminal that hides it. It accepts spaces and each alphabet. It never falls back to a pipe, an argument or an ordinary line, and it refuses a long input instead of cutting it. A signal that ends the program first shows the typing again.

### MOD-1. Establish ownership before admitting users

Default existing instances to personal. At first use of a new personal instance, allocate the owner exactly once under the setup writer lock. Do not require a directory entry. Preserve the current local launch and authorize its private operator session for that one owner. To require sign-in, Sam first proves an enabled local password or GitHub method. Commit the policy and invalidate automatic sessions together.

For a new shared instance, the operator uses a distinct local initialization command in an unused private instance root. Reserve the root exclusively and persist an initializing marker before serving anything. Require a verified method, show the selected administrator and confirm locally. Commit one owner, initial administrator grants and invitation-only registration together. Only the owning OS context can resume initialization. Reject an existing personal root even if it has no directory records. Never infer shared mode from a connection, a missing file or an invitation.

Separate the host operator from the app administrator. The operator owns the server files and process. Protect them from other OS users. A person who can replace the running program or its private state controls the host. Shared sign-in does not promise isolation from that operator.

Keep protected roots in a separate service-owned base under the usual instances directory layout. A visitor's personal discovery and status commands cannot enumerate this base. Use OS permissions and a protected service registration that pins the required access protocol, instance ID and allowed service executable. Refuse a legacy binary, incompatible running server or partial state before attaching. Do not fall back to a personal server of the same name. The host operator retains control of installation and backups.

Before switching a personal instance to explicit access, stop local work, close old clients and migrate the complete private state to the protected base under the instance lock. Check the service can reopen it and verify the chosen method. Retire the legacy working copy before committing the switch. Keep the transition marker until completion. On interruption require operator resume. Never publish two active copies. Keep any recovery backup outside legacy discovery.

### JOIN-1. Admit Lee on the same computer

Use the [enrollment transitions](#enrollment-transitions) for all clients. Sam issues a single-use invitation in Account or the CLI after an explicit invitation allowance. Scope it to the instance, an exact GitHub subject or a reserved local login, an optional unclaimed Individual and its revision, a deadline and a generation. Generate a random 32-byte value. Store only its digest. Show it once in a private view or interactive terminal. Sam shares it privately. Never place it in launch URLs or shell arguments. Default expiry is 24 hours. Withdrawing it or accepting it closes it permanently.

Lee enters the invitation through protected input, verifies the specified method, reviews the target and confirms. For a local invitation possession of the private value plus password enrollment for the reserved login constitutes acceptance. It does not verify an email address. Show no directory details before matching proof. Avoid a directory search for shared registration. Keep invitation errors generic. Reissue a lost value only by withdrawing the old invitation and creating a new one.

An administrator can independently enable local self-registration and creation on GitHub sign-in. Start with both off. Local registration requires a unique login and password. For GitHub use a policy allowlist of exact provider subjects for new Accounts. Resolve a current link first. Reserve invited logins and subjects against other registration paths while the invitation is live. A new registration requires review and confirmation, including when the provider proves an eligible subject. Grant only self-service access initially. Project access needs a separate current grant.

Under the same writer lock, reload the policy, issuer authority, target revision, uniqueness indexes and invitation. Recheck proof, audience and deadline before replacing the file. Write Account, methods, invitation consumption and success evidence in one replacement. A lost response leads to sign-in or status recovery. Never replay the request to grant another session.

#### Enrollment transitions

```mermaid
stateDiagram-v2
    [*] --> Offered : authorized invitation
    Offered --> Closed : withdrawn or expired
    Offered --> Review : matching proof
    [*] --> Review : eligible registration and proof
    Review --> Closed : cancelled or stale
    Review --> Active : confirm and commit
    Active --> [*]
    Closed --> [*]
```

A cancelled review discards its proof. An unused, valid invitation remains redeemable until its own deadline.

#### Invitations in the private file

The private value is 32 random bytes as base64url text. The file holds a SHA-256 digest of the instance ID and the value, so the value of an invitation to another instance is unknown here. The value is in the result of the issue and in no other place. That result has no text form and no JSON form.

- The administrator reviews the login or GitHub user and, if necessary, the Individual with its relationships. The issue is refused when that record changed after the review.
- The invitation keeps the version of the Individual. A later change of the record ends the way in. The administrator then withdraws the invitation and issues a new one.
- The value of a local invitation is its only proof, so a person who has it sees the reserved login and the Individual. The value of a GitHub invitation alone shows nothing. The person sees the Individual only after GitHub proved the invited user.
- Each refusal to an invited person has the same text.
- A new Account, its method, its profile, the spent invitation and the event are one new state, and one replacement of the file saves them. A repeated request finds a spent invitation. The person then signs in.
- An Account from a registration has no Individual. No new Account has a right.

#### Registration

The records hold who can create an Account without an invitation: each person who sets a password, and a list of GitHub users by their stable ID. Each part opens on its own, and both start closed. An empty list permits no GitHub user.

- Only an Account with the right to manage registration can change this, after a review of the exact change. The change has its own revision, so it does not end the session of a user. It does end each registration that waits, also when the settings are the same as before.
- A person registers with a method that the server just verified. The method must be free: no Account has it, also not as a link, and no invitation holds it. The access policy must also permit the method.
- The records are compared with the start of the attempt, as in a sign-in. A change of the method, the registration or the access policy in that time needs a new start.
- The new Account has this one method, no Individual and no right. Every refusal is the same.
- The server operations and the confirmation of the person come with task 4.3. They need the shared instance of task 4.1.

### AUTH-1. Separate the connection and the user

Preserve the existing Host and Origin checks and the two-part browser session. A shared client must never read the host's private server file. A bare visit returns 403 with instructions to use the installed launcher. A launch link or access code can establish a connection but cannot prove the endpoint to a shared user or identify that user. Require verified launch before collecting secrets, presenting device instructions or permitting enrollment.

Treat the loopback address as a location. Use an authenticated local channel to the operator's service. Verify the registered service owner and instance against protected OS configuration. Keep that channel open. The unprivileged launcher relays browser traffic through a private loopback listener it holds for the session. Bind a single-use launch challenge to this client, instance and server generation. Keep the upstream channel pinned for desktop and CLI too. Refuse redirects, endpoint changes and reconnection without verification. Never send operator secrets to clients. Require platform tests of this boundary before enabling shared use. Explicit OS sign-in additionally needs independent peer identity and a configured mapping. Ignore supplied names and the server's own OS login.

For local sign-in use an instance login and a password, independent of the OS name. Use a typed verifier port and a maintained Argon2id implementation. Do not implement a password hash in application code. The current packages establish no such implementation. Require a dependency and target compatibility test before enabling the method. Disable enrollment and refuse verification if the verifier is missing. Never change the selected method silently.

Use at least 15 characters, allow at least 64, check a local weak-password list, support paste and avoid truncation or logging. Bound the UTF-8 input before expensive work. Use a fresh salt and versioned parameters. Start at 19 MiB, two iterations and one lane or stronger. Bound concurrent work, use equivalent failure handling for unknown logins and apply retry limits per instance, client and login. Keep verifier data out of public setup projections. See [NIST password guidance](https://pages.nist.gov/800-63-4/sp800-63b.html) and [OWASP password storage](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html).

For GitHub, start a fresh Moon-Lander device grant for sign-in. Bind its purpose, provider, instance, client, expiry and policy revision. Verify the current subject again before confirmation. Cancel and discard late replies on client loss. Never reuse a PAT, a saved credential, a link review or the host's GitHub CLI. A link operation needs a current user and a separate confirmation. Shared users cannot run verification as the host's GitHub CLI user.

Track link and sign-in enablement separately. Migrate every GitHub link as link-only. Enrollment needs proof of the current Account and fresh device proof of the chosen subject, followed by explicit sign-in confirmation. For a new owner, invitation or eligible first sign-in, show and confirm that binding as part of creation. An existing subject without an enabled binding cannot start another registration. Disabling, unlinking or replacing a method advances its generation and invalidates pending approvals and sessions for the old generation under the writer lock. Count automatic OS trust only while enabled. Recheck the remaining methods before disabling any method or changing policy.

#### GitHub approval

`pkgs/server/github_sign_in.mbt` holds the approvals that wait, in memory only. It is a different registry from the link reviews, and no operation in it takes a token.

- One approval belongs to one client and one purpose: sign in, or permit sign-in with one named link. A new start of a client replaces its earlier approval. Each approval has its own private handle.
- The person gets at most 15 minutes to approve on GitHub, or less when GitHub says so. Then they get 5 minutes to look at the user and confirm. The server asks GitHub for the user again at the confirmation and compares the stable ID.
- A cancel, a lost client, a replacement and the end of the time remove the approval. A reply that comes later finds nothing and changes nothing. Only the confirmation writes a file.
- A sign-in compares the subject with the records from the start. A link that is replaced, removed, or disabled and enabled again in that time gives no session.
- A user who is unknown, not linked or linked only gets one and the same refusal.
- The server holds at most 16 approvals, one for each client. A person with 16 clients can therefore keep others waiting. Task 3.1 limits the clients of one computer user, because only the verified launch knows that user.

#### Facts of one Account

The server shows the setup as one Account sees it. The directory is the same for all. The persona, the links, their history, the credential references and the passwords come only from the profile of that Account. The facts of the other Accounts stay beside it unchanged, and only a save and the check of a password read them.

- A file with a missing, repeated or damaged profile is refused for each Account.
- On a shared instance a link can name only the Individual that the Account already has. The choice of people offers no other record. Only an invitation makes that connection.
- A shared user gets one display profile, made from their own Individual, login or GitHub user. The server does not ask the tools of the host.
- An Account without an Individual can hold GitHub links. Such a link names no person and changes no directory record. Only a shared instance has such Accounts, and only an invitation gives an Account an Individual. The owner of a personal instance still chooses their Individual first. Files before version 4 and personal files without that Individual are refused.
- The server finds the Account of the caller for each request, but the operations still use the view of the owner. The server opens only a personal instance that a trusted launch can use, so that Account is always the owner. The shared part of task 3.2 gives the operations the view of the caller.

### SES-1. Bind every protected path

After proof, rotate the connection credentials and issue a fresh opaque session for one Account, instance, client, method, policy revision and server generation. Enforce a proposed 30-minute idle and 12-hour absolute limit for explicit sign-in. Background polls do not renew it. Keep the user mapping server-side. Preserve the HttpOnly, SameSite cookie and origin-bound view key. Keep the user proof in memory. On reload a valid view can reestablish its own access only through the same live binding. Never restore a principal from local storage.

The CLI receives its own grant. Keep it in a per-user protected store only by consent. Otherwise run the requested operation in the sign-in process and discard the grant on exit. Use separate keys from the GitHub credential vault. A missing or locked store must not downgrade explicit sign-in. Refuse redirected secret input. Keep operator start, stop and local connection issuance in a separate control path. A program secret alone cannot execute user operations in shared or explicit mode.

Carry the caller through the [access decision](#access-decision). Guard the hub handshake, greeting, queries, mutations, subscriptions, broadcast recipients, file and document routes, tool discovery, tool calls, streams, private GitHub operations and background dispatch. Classify every registered operation and reject unclassified ones. Use exact instance and resource IDs. Construct the current authorization request from server facts. Only Moon-Lander Allow admits work. A human cannot borrow a service grant. A hosted tool keeps its separate actor, grantor and scope. Reject privileged enrollment through generic program or tool operations.

Check the session and current authority before accepting work and before a delayed effect or delivery. On sign-out invalidate that client, stop its subscriptions, retire pending reviews and clear private UI state, drafts and view secrets. Mark other tabs using the same revoked session signed out. Keep unrelated clients independent. On expiry return only to permitted locations after sign-in. Never replay a mutation. On restart discard all sessions. A fresh trusted personal launch can resume offline.

Build the initial Moon-Lander policy from private, versioned grants written during setup and enrollment. Map the owner to invitation and registration management. Scope member grants to self-service on the exact Account. For wave 2 new members start without project grants. Adding project grants through administration is deferred. Require an independent current grant for every project operation. Test the production policy with both a permitted read of one's own Account and a denied read of a peer's Account.

Keep the Activity tab, diagnostic snapshots, process lists, diagnostic pushes, stop and peer link issuance out of shared sessions, including the first administrator's. A personal operator needs current permission on the selected target. Never mint a shared entry through Activity. Shared clients use the dedicated launcher even on the operator's computer.

#### User sessions

`pkgs/server/accounts` holds the rules of the sessions, and `pkgs/server/user_sessions.mbt` adds the clock and the latest records. The sessions are in memory only.

- A client has at most one user session. A new sign-in ends the earlier one, also when it is the same user, and cancels the approval that the client still waits for. A failed sign-in changes nothing.
- A request names its client and its session. Delayed work keeps the session in which it started, so the work of one user cannot continue as the next user of the same client.
- An explicit sign-in ends after 30 minutes without an action of the person, and after 12 hours in each case. A poll, a push and delayed work use a session but never renew it. The trusted local launch has no time limit, because it gave no proof that can become old.
- A clock that moves back by more than one minute ends the explicit sign-ins, because their age is then not known. Smaller corrections change nothing. Many small steps back count together.
- Each saved change of the setup file compares all sessions with the new records. A session that no longer agrees ends at once, and its client loses the approval that it waits for. The store names each client whose session the records or the clock ended, also when a sign-in on a different client finds it, so the server can stop what that client still receives. Each use of a session makes the same comparison with the latest records.
- The server keeps the latest records in memory. It holds the lock of the instance, so no other server writes the file. A save replaces the records. After a failed save the next request reads the file again, and a request that already runs continues. A read that started before a save has no effect.
- Each opened link or access code gives one client. Its identifier is a digest of its view key, so it cannot give the key back. On a personal instance the client gets a session of the owner at once. A login without a user session gets no hub, event or reply.
- A program with the secret of the server acts as the owner, and only while the trusted local launch is enough. It has no session.
- The owner of an instance without a saved setup gets an Account ID in memory, and the first save uses it. So a view that was open before the first save keeps its access.
- `POST /session/end` ends the access of the browser or window that sends it. It needs a cookie and a view key of this browser, so another local server that only reads the cookie cannot sign a user out. It ends the cookie and the key, the user session, the open connections and the pending link reviews of each tab. A save that started completes, but the client does not get its result. A different browser, the desktop window, a program with the secret and a running agent session continue.
- Sign-out also ends each link of the server that can still work. A link works for 10 minutes, so without this rule the next person at the same browser could open it again from the history. The server cannot know each link that a browser opened, because a browser that closed has no cookie any more. A different browser that opened a link keeps its session. An access code works only once, so a code that nobody used stays.
- A second link in the same browser replaces the cookie and the view key, and the earlier session continues for its open tabs. The server joins the new session to the browser of the cookie that comes with the request, and sign-out ends all of them. The cookie alone is enough for this, because it gives no access. When the request has no cookie, the sessions are separate, and the browser has lost the cookie and the key of the earlier one. A shared instance must also compare the Account before it joins two sessions.
- A view that signs out removes its view key, drops its drafts with the page and does not connect again. Without an answer the page does not say that the user signed out, because it cannot know. A retry is safe. The display choices stay in a personal instance, because all its users are the operator. Shared access must keep them for each Account.
- The address `/?signed_out=browser` or `/?signed_out=desktop` selects only the words of the page without a session. It changes no access.
- The explicit sign-in, the new cookie and view key after a proof, and the limit of clients for one computer user wait for the verified launch of task 2.1.

#### Access decision

```mermaid
flowchart LR
  A[Verified connection] --> B{Current user or machine grant?}
  B -->|No| C[Sign in or refuse]
  B -->|Yes| D[Resolve Principal and resource]
  D --> E{Current allowance?}
  E -->|Yes| F[Perform scoped work]
  E -->|No or unknown| G[Refuse]
```

#### First policy

`pkgs/server/access` makes the Moon-Lander policy of an instance from its latest account records and decides each need of a user. It is a pure package.

- The tool registry already gives the scope and the effect of each command, and a test compares it with the commands of the server. The package derives the kind of each command from it, so there is no second list to keep. A command without a place in the registry has no kind and is refused.
- A command of a project or a workspace needs the permission for that one project and that effect. A permission to read does not permit a change.
- Of the commands for the whole instance, each user can use `app_info`, `list_profiles` and the personal actions of `guided_setup`. All others, such as Activity, the diagnostics, stop, launch links, the project list, agent sessions and the configuration files, belong to the operator. The edits of the directory, the factory setup and each verification or link with the GitHub CLI of the operator also belong there.
- The reply of `guided_setup` shows the project and the workspace that the request names. Such a request also needs the permission to read that project. On a shared instance the reply to a request without a project must not use the last opened project.
- On a shared instance nobody is the operator, also not the administrator. Each user has self-service on their own Account only. The administrator cannot open the Account of another user.
- The rights to manage invitations and to manage registration are stored grants in `setup.json`, one for each Account and right. The setup of a shared instance writes both for the first administrator. A personal instance has no grants, and a file that says otherwise is refused.
- The owner of a personal instance can do all work on the computer and on each project of the instance, as before.
- A request needs the permission for each project that it names. A command of a project that names none needs the operator. The policy says who can use a project, and the command says if the project exists.
- `pkgs/server/authority.mbt` asks the policy before each command of the hub, the control calls, the tools and the setup assistance, and before the private GitHub requests and the streams of agent sessions. Before the reply, the text of an error and each part of a stream, it checks that the user still has access. That check does not ask the policy again, so task 3.2 must do so before a grant can end in the middle of a command. A refusal has one text and does not show which part of a request was wrong.
- An agent is not a user. It keeps the exact grant of its turn and never gets the rights of the owner.
- The events have no kind yet, so only a client with a trusted local launch gets them, the greeting included. The shared part of task 3.2 gives each event a kind.
- The server reads the records at the first request after a start and after a failed save. When it cannot read them, it refuses each command, because it then cannot know who may enter. A link shows what to repair, and the operator can still see the status and stop the server.

### UI-1. Make the path back explicit

For personal GitHub linking, **Back** in the browser and **B** in native setup return to the verified selection. The private `reselect` request replaces the review handle while keeping the original client, identity, setup snapshot and expiry. The new selection starts without consent to save. The old handle can only cancel the outstanding selection if the reply was lost. It cannot confirm the replacement. Disconnect has no selection to revisit.

After a confirmation attempt the browser discards the previous Account report. If the new report is unavailable, show **Retry Account status**. Changing sections cannot restore the old link or submit a second confirmation. The CLI reads status before returning to the checklist.

Lee sees the instance and permitted methods before protected work. Start device approval with a visible address, code, expiry and Cancel. Return focus on cancellation. Give password fields accessible labels and hidden input. Show the Account and Individual separately before enrollment. Offer sign-out in the existing Account item and a clear signed-out state. Scope saved display choices to the Account. On shared instances never enumerate host profiles. Keep instance directory edits subject to authorization.

Expose equivalent CLI operations for new shared setup, method and registration policy, invite, withdraw, join, register, sign in, status and sign out. Give scripts a stable sign-in-required result. Keep the existing personal setup path. Invitations and passwords never use ordinary stdout, JSON or command arguments. Update the Home, CLI and server guides and screenshots using synthetic people.

Use a distinct shared connection selector in the CLI and desktop launcher. Look up the exact registered service. The desktop host uses the same verification without requiring the CLI. A visitor never invokes personal startup, status, restart or log recovery. For explicit personal browser access, a separate per-user launcher process holds the verified channel after the web command exits, including with `--no-open`. End it on launch expiry or when the last bound view ends. Reject pasted URLs and codes on relay loss. Require a verified relaunch. For a personal folder argument, finish sign-in in the command before checking access, adding or opening the folder. Shared attach refuses folder arguments.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Two users share one operating system login | Require separate explicit app sessions. Disclose that the OS user controls their own files and processes. |
| A stale approval outlives its invitation or method | Recheck current state at commit, including after awaits. Serialize method removal and policy updates. |
| A user claims an existing directory entry | Require a bound invitation for shared claims and verify the record revision. |
| A failed dependency locks out a user | Probe before enabling a method, preserve another verified method and keep operator recovery separate from sign-in. |
| Data leaks before the first command | Filter initial state, notifications, caches and streams for each recipient. Exercise actual transports. |

## Migration Plan

1. Preserve reads of setup versions 1, 2 and 3. Keep existing version 3 Account IDs, subjects, audit, generations and store references. For older files allocate the owner once at the first committed edit. Existing data stays personal. Do not rewrite on a status read.
2. Introduce a private version 4 envelope for instance mode, stable ID, policy revision, directory references, Account records and invitation digests. Keep one shared directory and Account-specific persona, method, link, history and credential state. Keep private metadata outside public reports and workspace exports. Validate the entire envelope and atomically replace it with audit under the same lock. Record initialization and the expected instance ID separately in protected operator state before enabling explicit access. Refuse missing, mismatched, unsupported or damaged state on initialized roots. Never silently bootstrap another owner.
3. Before upgrade stop the instance and protect a backup. Never open a shared instance with an older build that cannot enforce sign-in. For rollback restore only a compatible personal backup to an isolated root. Invalidate sessions, check retired credential generations and reconcile cleanup before reuse. If that cannot be proven safe, require verification again. Keep the original private data for forward recovery.
