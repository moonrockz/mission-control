# Spec Delta

## MODIFIED Requirements

### Requirement: Base reference
WHEN the client requests repository-wide runs or tracked activity with eligible branches, the server SHALL use as the base the reference that `refs/remotes/origin/HEAD` points to, or `origin/main` when that reference is missing, or `main` when both are missing, and SHALL give the name of the base and the time of its last update in the reply.

#### Scenario: Remote default branch
- **WHEN** `refs/remotes/origin/HEAD` points to `origin/trunk`
- **THEN** the reply names `origin/trunk` as the base

#### Scenario: No remote
- **WHEN** the repository has no remote and has a branch `main`
- **THEN** the reply names `main` as the base

#### Scenario: No base
- **WHEN** the client requests repository-wide runs and the repository has no `origin/HEAD`, no `origin/main` and no `main`
- **THEN** the reply is unavailable with the reason that the base reference is missing

#### Scenario: New repository without a commit
- **WHEN** the sole registered checkout is unborn and there is no base
- **THEN** tracked activity is empty while repository discovery reports the missing base

### Requirement: Branch runs
WHEN the client requests repository-wide runs and a branch (local or on `origin`) has at least one commit that is not in the base, and has a merge base with the base, the server SHALL give one run or one parked run for that branch name. WHERE a local branch and a branch of `origin` have the same name, the server SHALL give one run or one parked run and SHALL use the tip with the later commit.

#### Scenario: Local and remote branch
- **WHEN** the local branch `feat/a` and `origin/feat/a` both have commits that are not in the base
- **THEN** the reply has one run for `feat/a`

#### Scenario: Branch without a merge base
- **WHEN** the orphan branch `evidence/screens` has no merge base with the base
- **THEN** the reply has no run for `evidence/screens`

#### Scenario: Branch with no new commit
- **WHEN** the branch `fix/old` has only commits that are in the base
- **THEN** the reply has no run for `fix/old`

### Requirement: Change runs
WHEN the client requests repository-wide runs and a folder in `openspec/changes/` of the base, other than `archive`, is not changed by the commits of a branch run, the server SHALL give one run for that change with no branch.

#### Scenario: Change on the base with no branch
- **WHEN** the base has `openspec/changes/add-docx-format-adapter/` and no branch run changes that folder
- **THEN** the reply has a run `add-docx-format-adapter` of the kind `Change` with no branch

### Requirement: Open pull requests of a project
WHERE the client requests repository-wide runs and the pull request state is `Known`, the server SHALL give each open pull request of the project, with its number, title, draft state, URL and head branch name, also WHEN no run has its branch.

#### Scenario: Branch not fetched
- **WHEN** the open pull request #130 has a head branch that the repository does not have
- **THEN** the reply lists #130 in the open pull requests of the project, and no run names it

### Requirement: Recent merges
WHERE the client requests repository-wide runs and a GitHub source is available, the server SHALL give the pull requests of the project that merged in the 24 hours before the request, with the number, the title, the URL and the time of the merge.

#### Scenario: Merged 30 hours ago
- **WHEN** #105 merged 30 hours before the request
- **THEN** the reply does not list #105

#### Scenario: Merged today
- **WHEN** #112 merged 3 hours before the request
- **THEN** the reply lists #112 with its title and the time of its merge

### Requirement: Live runs availability in runs reply
WHERE the client requests repository-wide runs and the live run store is readable, the server SHALL include every live run summary of the project in the runs reply, including container runs with no Git branch. IF the live run store cannot be read or contains an unsupported schema version, THEN the server SHALL still return the derived Git runs and SHALL report that live run state is unavailable with the reason.

#### Scenario: Container campaign run without a Git branch
- **WHEN** a project has an active `Campaign` live run bound to a work item with no Git branch
- **THEN** the runs reply lists that campaign run in the project live runs alongside the derived Git runs

#### Scenario: Unreadable live run store degrades gracefully
- **WHEN** the live run store fails real-path containment or encounters an unsupported future schema version during a runs request for a valid Git project
- **THEN** the runs reply still returns the derived Git runs and reports the live-run store failure reason

## ADDED Requirements

### Requirement: Tracked branch activity
WHEN a client requests tracked activity, the server SHALL consider only distinct local branch names and tips checked out in present registered workspaces of the project, apply the usual merge-base, commit, parking, health and ordering rules to those tips, and avoid enumerating worktrees, unrelated branch refs or changes on the base.

#### Scenario: A remote tip has moved ahead
- **WHEN** the registered checkout has two commits after the base and the same branch on origin has three
- **THEN** tracked activity measures the two local commits and discovery retains the repository-wide rule

#### Scenario: Detached and unborn checkouts
- **WHEN** registered checkouts are detached, missing or unborn and the store is available
- **THEN** the tracked result is empty without history or pull request reads

### Requirement: Tracked supplemental data
WHEN the server returns tracked activity, the server SHALL include only open pull requests and recent merges with a same-repository head on an eligible branch and only live summaries explicitly bound to an eligible branch. IF the live store is unreadable, THEN the server SHALL return derived activity with the live failure reason.

#### Scenario: Same name on a fork
- **WHEN** a fork has a pull request named like a registered branch and an unrelated project campaign has no branch
- **THEN** neither appears in tracked activity and both remain available in the repository-wide response

#### Scenario: Switch branches externally
- **WHEN** a registered checkout switches from billing to invoices and the next tracked refresh succeeds
- **THEN** only invoices contributes activity from that checkout and the workspace identifier stays the same
