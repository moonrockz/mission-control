# app/runs Specification

## Purpose

Derive the runs of a project from the data that a Git repository already has: its branches, its OpenSpec changes and its pull requests. A run is a piece of work in flight: an OpenSpec change, a campaign, a spike or a branch in no flow. The server gives each run its place, its size against the budget, its idle time and its health, and changes nothing in the repository.

Example: the branch `feat/structure-provider-extensions` has 27 commits after the base `origin/main`. Its commits change the folder `openspec/changes/add-structure-provider-extensions/`. The server gives one run of the kind `Change`, with 1 of 15 tasks ticked, the open pull request of the branch, and the health `Off plan`, because 6 commits came after its last delivery commit.

## Requirements

### Requirement: Read-only derivation
WHEN the server derives the runs of a project, the server SHALL only read the repository and SHALL NOT change a reference, the index, a working tree or the configuration of the repository.

#### Scenario: No fetch
- **WHEN** a client asks for the runs of a project whose remote has new commits
- **THEN** the reply uses the references that the repository has, and the repository has no new reference after the call

### Requirement: Base reference
WHEN the server derives the runs of a project, the server SHALL use as the base the reference that `refs/remotes/origin/HEAD` points to, or `origin/main` when that reference is missing, or `main` when both are missing, and SHALL give the name of the base and the time of its last update in the reply.

#### Scenario: Remote default branch
- **WHEN** `refs/remotes/origin/HEAD` points to `origin/trunk`
- **THEN** the reply names `origin/trunk` as the base

#### Scenario: No remote
- **WHEN** the repository has no remote and has a branch `main`
- **THEN** the reply names `main` as the base

#### Scenario: No base
- **WHEN** the repository has no `origin/HEAD`, no `origin/main` and no `main`
- **THEN** the reply is unavailable with the reason that the base reference is missing

### Requirement: Branch runs
WHEN a local branch or a branch of `origin` has at least one commit that is not in the base, and has a merge base with the base, the server SHALL give one run or one parked run for that branch name. WHERE a local branch and a branch of `origin` have the same name, the server SHALL give one run or one parked run and SHALL use the tip with the later commit.

#### Scenario: Local and remote branch
- **WHEN** the local branch `feat/a` and `origin/feat/a` both have commits that are not in the base
- **THEN** the reply has one run for `feat/a`

#### Scenario: Branch without a merge base
- **WHEN** the orphan branch `evidence/screens` has no merge base with the base
- **THEN** the reply has no run for `evidence/screens`

#### Scenario: Branch with no new commit
- **WHEN** the branch `fix/old` has only commits that are in the base
- **THEN** the reply has no run for `fix/old`

### Requirement: Branch with only merge commits
WHERE all the commits after the base of a branch that is not parked are merge commits, the server SHALL give no run for that branch.

#### Scenario: Merge commits only
- **WHEN** the branch `sync/main` has a commit of today after the base, and that commit is a merge commit
- **THEN** the reply has no run for `sync/main`

### Requirement: Change runs
WHEN a folder in `openspec/changes/` of the base, other than `archive`, is not changed by the commits of a branch run, the server SHALL give one run for that change with no branch.

#### Scenario: Change on the base with no branch
- **WHEN** the base has `openspec/changes/add-docx-format-adapter/` and no branch run changes that folder
- **THEN** the reply has a run `add-docx-format-adapter` of the kind `Change` with no branch

### Requirement: Kind of a run
The server SHALL give each run the first kind that applies, in this order: `Spike` WHEN its branch name starts with `spike/`; `Campaign` WHEN its branch name starts with `campaign/` or its commits change two or more change folders; `Change` WHEN its commits change one change folder or the run has no branch; and `Branch` otherwise.

#### Scenario: Campaign by its changes
- **WHEN** the commits of the branch `feat/extensions` change the folders of three changes
- **THEN** the run of `feat/extensions` has the kind `Campaign` and names the three changes

#### Scenario: Spike before Campaign
- **WHEN** the commits of the branch `spike/shell` change the folders of two changes
- **THEN** the run of `spike/shell` has the kind `Spike`

#### Scenario: Branch in no flow
- **WHEN** the commits of the branch `ci/windows-unzip` change no change folder
- **THEN** the run of `ci/windows-unzip` has the kind `Branch`

### Requirement: Size of a run
The server SHALL give for each branch run the number of commits, the requirement lines, the delivery lines, the commits after the last delivery commit and the requirement lines after the last delivery commit. A requirement line SHALL be a line that a commit adds to a file under `openspec/changes/` and not under `openspec/changes/archive/`. Each other added line SHALL be a delivery line. The server SHALL NOT count merge commits or removed lines.

#### Scenario: Requirements after the last delivery
- **WHEN** a branch has one commit that adds 40 lines of code and then two commits that add 300 lines under `openspec/changes/`
- **THEN** the run has 3 commits, 300 requirement lines, 40 delivery lines, 2 commits after the last delivery commit and 300 requirement lines after the last delivery commit

#### Scenario: Archive of a change
- **WHEN** a commit moves the 2,500 lines of `openspec/changes/add-x/` to `openspec/changes/archive/2026-12-09-add-x/`
- **THEN** the 2,500 lines count as delivery lines, and the folder under `archive/` is not a change folder of the run

#### Scenario: Moved file
- **WHEN** a commit moves a file of code to a different folder
- **THEN** the lines of the file count as delivery lines

### Requirement: Tasks of a run
The server SHALL give for each run the number of ticked tasks and the number of all tasks of each change that the run names, from `tasks.md` at the tip of its branch, or at the base for a run with no branch. A ticked task SHALL be a line that starts with `- [x]` or `- [X]`, and an open task SHALL be a line that starts with `- [ ]`. WHERE `tasks.md` is missing, the change SHALL have 0 of 0 tasks.

#### Scenario: No tasks file
- **WHEN** a change at the tip of the branch has no `tasks.md`
- **THEN** the run gives 0 of 0 tasks for that change and the reply is available

#### Scenario: Tasks at the tip
- **WHEN** `tasks.md` of the change at the tip of the branch has 2 lines with `- [x]` and 35 lines with `- [ ]`
- **THEN** the run gives 2 of 37 tasks ticked

### Requirement: Idle time of a run
The server SHALL give for each run the time of its last commit: the committer time of the tip for a branch run, or the committer time of the last commit of the base that changed the change folder for a run with no branch.

#### Scenario: Idle branch
- **WHEN** the last commit of a branch is from 2026-12-08 10:00 UTC
- **THEN** the run gives 2026-12-08 10:00 UTC as the time of its last commit

### Requirement: Pull requests of a run
WHERE a GitHub source is available, which in this version is the `gh` command with a login, the server SHALL give for each branch run the number, the title, the draft state and the URL of the open pull request whose head is that branch in the same repository. WHERE no GitHub source is available or the source fails, the server SHALL give the runs from Git with the pull request state `Unknown` and SHALL give the reason in the reply.

#### Scenario: Open pull request
- **WHEN** the open pull request #121 has the head `release/v0.13.0`
- **THEN** the run of `release/v0.13.0` names #121 and its title

#### Scenario: Pull request from a fork
- **WHEN** an open pull request from a fork has the head branch name `fix/typo`, and the repository has a branch run `fix/typo`
- **THEN** the run of `fix/typo` names no pull request

#### Scenario: No gh
- **WHEN** `gh` is not installed and a client asks for the runs
- **THEN** the reply has the runs from Git, each with the pull request state `Unknown`, and a note that `gh` is missing

### Requirement: Open pull requests of a project
WHERE the pull request state is `Known`, the server SHALL give each open pull request of the project, with its number, title, draft state, URL and head branch name, also WHEN no run has its branch.

#### Scenario: Branch not fetched
- **WHEN** the open pull request #130 has a head branch that the repository does not have
- **THEN** the reply lists #130 in the open pull requests of the project, and no run names it

### Requirement: Cache of pull requests
WHEN a client asks for the runs of a project within 60 seconds after the server read the pull requests of that project, the server SHALL use the earlier result and SHALL NOT read the GitHub source again. The server SHALL read Git again for each request.

#### Scenario: Two requests in 60 seconds
- **WHEN** a client asks for the runs of a project two times in 10 seconds
- **THEN** the server reads the GitHub source one time and reads Git two times

### Requirement: Recent merges
WHERE a GitHub source is available, the server SHALL give the pull requests of the project that merged in the 24 hours before the request, with the number, the title, the URL and the time of the merge.

#### Scenario: Merged 30 hours ago
- **WHEN** #105 merged 30 hours before the request
- **THEN** the reply does not list #105

#### Scenario: Merged today
- **WHEN** #112 merged 3 hours before the request
- **THEN** the reply lists #112 with its title and the time of its merge

### Requirement: Merged pull requests of a project
WHERE a GitHub source is available, the server SHALL read the merged pull requests of a project in one read of at most the 100 newest, each with its number, title, URL, time of the merge, head branch name and whether its head is in a different repository, and SHALL use that one read for the parked runs and for the recent merges.

#### Scenario: One read for two uses
- **WHEN** a client asks for the runs of a project and the server has no result of the last 60 seconds for that project
- **THEN** the server reads the open pull requests one time and the merged pull requests one time

### Requirement: Parked runs
The server SHALL give each parked run in the list of parked runs of the reply, with its branch or its change, the time of its last commit and its reason, and SHALL NOT give it in the list of runs.

#### Scenario: Squash-merged branch
- **WHEN** the merged pull request #96 has the head `feat/old`, and the branch `feat/old` has commits that are not in the base and no open pull request
- **THEN** the parked runs have `feat/old` with the reason `Merged` and #96, and the runs have no run for `feat/old`

### Requirement: Parked by a merge
WHEN the pull request state is `Known`, a branch has no open pull request in the same repository, and its name is the head branch of a merged pull request of the same repository, the server SHALL give the branch as a parked run with the reason `Merged` and the number of the newest such pull request.

#### Scenario: Branch with a new pull request
- **WHEN** the branch `feat/again` is the head of the merged pull request #90 and of the open pull request #130
- **THEN** the runs have a run for `feat/again`, and the parked runs do not have it

#### Scenario: Merge from a fork
- **WHEN** the merged pull request #88 from a fork has the head branch name `fix/typo`, the repository has a branch `fix/typo` with no open pull request, and its last commit is 1 day old
- **THEN** the runs have a run for `fix/typo`, and the parked runs do not have it

#### Scenario: Merged before idle
- **WHEN** the branch `feat/old` is the head of the merged pull request #96 and its last commit is 10 days old
- **THEN** the parked run of `feat/old` has the reason `Merged` and #96

### Requirement: Parked by idle time
WHEN a branch is not parked by a merge and its last commit is older than 3 days, the server SHALL give it as a parked run with the reason `Idle`. WHEN a run with no branch has the health `Idle`, the server SHALL give it as a parked run with the reason `Idle`.

#### Scenario: Old branch
- **WHEN** a branch is the head of no merged pull request, and its last commit is 5 days old
- **THEN** the parked runs have the branch with the reason `Idle`, also when its commits after its last delivery commit are above the budget of `Off plan`

#### Scenario: Unknown pull requests and a new branch
- **WHEN** the pull request state is `Unknown` and the last commit of a branch is 1 day old
- **THEN** the runs have a run for the branch, and the parked runs do not have it

#### Scenario: Idle change on the base
- **WHEN** a change on the base with no branch has 0 of 15 tasks ticked and no other health applies
- **THEN** the parked runs have the change with the reason `Idle`, and the runs do not have it

### Requirement: No reads of a parked branch
WHEN the server derives the runs of a project, the server SHALL decide whether a branch is parked from the merged pull requests and the committer time of the tip that `git for-each-ref` gives, before it reads the commits of the branch. WHEN a branch is parked, the server SHALL NOT run `git log`, `git ls-tree` or `git show` for that branch.

#### Scenario: Count of the reads
- **WHEN** a project has one branch with a commit of today and one branch that is the head of a merged pull request, and neither names a change
- **THEN** the server runs `git merge-base` for both branches, and runs `git log` only for the branch with the commit of today

### Requirement: Health of a run
The server SHALL give each run exactly one health, the first that applies in this order: `Off plan`, `Stuck`, `Drifting`, `Idle`, `On plan`.

#### Scenario: Off plan before Drifting
- **WHEN** a run has no open pull request and 7 commits after its last delivery commit
- **THEN** the run has the health `Off plan` and not `Drifting`

### Requirement: Off plan health
WHEN a run has more than 5 commits, or more than 2,000 requirement lines, after its last delivery commit, the server SHALL give it the health `Off plan`.

#### Scenario: Over the line budget
- **WHEN** a run has 2,400 requirement lines after its last delivery commit
- **THEN** the run has the health `Off plan`

### Requirement: Stuck health
WHEN the changes of a run have at least one task, each task is ticked, and a folder of those changes is still in `openspec/changes/` of the base, the server SHALL give the run the health `Stuck`.

#### Scenario: No tasks is not stuck
- **WHEN** a run with no branch has 0 of 0 tasks
- **THEN** the run does not have the health `Stuck`

#### Scenario: Done and not archived
- **WHEN** a run with no branch has 13 of 13 tasks ticked and its folder is in `openspec/changes/` of the base
- **THEN** the run has the health `Stuck`

### Requirement: Drifting health
WHEN the pull request state is `Known`, a run has no open pull request, and it has 3 or more commits, or 1,000 or more requirement lines, after its last delivery commit, the server SHALL give it the health `Drifting`.

#### Scenario: Requirements grow with no pull request
- **WHEN** a run has no open pull request and 4 commits after its last delivery commit, with 500 requirement lines
- **THEN** the run has the health `Drifting`

#### Scenario: Unknown pull requests
- **WHEN** the pull request state is `Unknown` and a run has 4 commits after its last delivery commit
- **THEN** the run does not have the health `Drifting`

### Requirement: Idle health
WHEN a run has no commit after the base and no ticked task, or its last commit is older than 3 days, the server SHALL give it the health `Idle`.

#### Scenario: Not started
- **WHEN** a run with no branch has 0 of 15 tasks ticked
- **THEN** the run has the health `Idle`

#### Scenario: Old change on the base
- **WHEN** the last commit of the base that changed the folder of a run with no branch is 5 days old, and no other health applies
- **THEN** the run has the health `Idle`

### Requirement: Order of the runs
The server SHALL give the runs in the order of runs of the contracts, and the parked runs in the order of parked runs of the contracts.

#### Scenario: Off plan first
- **WHEN** a project has one `On plan` run and one `Off plan` run
- **THEN** the reply gives the `Off plan` run first

### Requirement: Unavailable repository
IF the project folder is not a Git repository, or `git` fails, THEN the server SHALL give an unavailable reply with the reason, and SHALL NOT give a partial list of runs.

#### Scenario: Folder is not a repository
- **WHEN** a client asks for the runs of a project whose folder has no Git repository
- **THEN** the reply is unavailable with the reason that the folder is not a Git repository
