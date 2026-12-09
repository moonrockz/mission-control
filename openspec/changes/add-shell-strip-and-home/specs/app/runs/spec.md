# Spec Delta

## Purpose

Derive the runs of a project from the data that a Git repository already has: its branches, its OpenSpec changes and its pull requests. A run is a piece of work in flight: an OpenSpec change, a campaign, a spike or a branch in no flow. The server gives each run its place, its size against the budget, its idle time and its health, and changes nothing in the repository.

Example: the branch `feat/structure-provider-extensions` has 27 commits after the base `origin/main`. Its commits change the folder `openspec/changes/add-structure-provider-extensions/`. The server gives one run of the kind `Change`, with 1 of 15 tasks ticked, the open pull request of the branch, and the health `Off plan`, because 6 commits came after its last delivery commit.

## ADDED Requirements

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
WHEN a local branch or a branch of `origin` has at least one commit that is not a merge commit and is not in the base, and has a merge base with the base, the server SHALL give one run for that branch name. WHERE a local branch and a branch of `origin` have the same name, the server SHALL give one run and SHALL use the tip with the later commit.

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
WHEN a folder in `openspec/changes/` of the base, other than `archive`, is not changed by the commits of a branch run, the server SHALL give one run for that change with no branch.

#### Scenario: Change on the base with no branch
- **WHEN** the base has `openspec/changes/add-docx-format-adapter/` and no branch run changes that folder
- **THEN** the reply has a run `add-docx-format-adapter` of the kind `Change` with no branch

### Requirement: Kind of a run
The server SHALL give each run one kind: `Campaign` WHEN its branch name starts with `campaign/` or its commits change two or more change folders, `Spike` WHEN its branch name starts with `spike/`, `Change` WHEN its commits change one change folder or the run has no branch, and `Branch` otherwise.

#### Scenario: Campaign by its changes
- **WHEN** the commits of the branch `feat/extensions` change the folders of three changes
- **THEN** the run of `feat/extensions` has the kind `Campaign` and names the three changes

#### Scenario: Branch in no flow
- **WHEN** the commits of the branch `ci/windows-unzip` change no change folder
- **THEN** the run of `ci/windows-unzip` has the kind `Branch`

### Requirement: Size of a run
The server SHALL give for each branch run the number of commits, the requirement lines, the delivery lines, the commits after the last delivery commit and the requirement lines after the last delivery commit. A requirement line SHALL be a line that a commit adds to a file under `openspec/changes/`, and each other added line SHALL be a delivery line. The server SHALL NOT count merge commits or removed lines.

#### Scenario: Requirements after the last delivery
- **WHEN** a branch has one commit that adds 40 lines of code and then two commits that add 300 lines under `openspec/changes/`
- **THEN** the run has 3 commits, 300 requirement lines, 40 delivery lines, 2 commits after the last delivery commit and 300 requirement lines after the last delivery commit

#### Scenario: Moved file
- **WHEN** a commit moves a file of code to a different folder
- **THEN** the lines of the file count as delivery lines

### Requirement: Tasks of a run
The server SHALL give for each run the number of ticked tasks and the number of all tasks of each change that the run names, from `tasks.md` at the tip of its branch, or at the base for a run with no branch. A ticked task SHALL be a line that starts with `- [x]` or `- [X]`, and an open task SHALL be a line that starts with `- [ ]`.

#### Scenario: Tasks at the tip
- **WHEN** `tasks.md` of the change at the tip of the branch has 2 lines with `- [x]` and 35 lines with `- [ ]`
- **THEN** the run gives 2 of 37 tasks ticked

### Requirement: Idle time of a run
The server SHALL give for each run the time of its last commit: the committer time of the tip for a branch run, or the committer time of the last commit of the base that changed the change folder for a run with no branch.

#### Scenario: Idle branch
- **WHEN** the last commit of a branch is from 2026-12-08 10:00 UTC
- **THEN** the run gives 2026-12-08 10:00 UTC as the time of its last commit

### Requirement: Pull requests of a run
WHERE the `gh` command is available and has a login, the server SHALL give for each branch run the number, the title and the draft state of the open pull request whose head is that branch. WHERE `gh` is missing, has no login or fails, the server SHALL give the runs from Git with the pull request state `Unknown` and SHALL give the reason in the reply.

#### Scenario: Open pull request
- **WHEN** the open pull request #121 has the head `release/v0.13.0`
- **THEN** the run of `release/v0.13.0` names #121 and its title

#### Scenario: No gh
- **WHEN** `gh` is not installed and a client asks for the runs
- **THEN** the reply has the runs from Git, each with the pull request state `Unknown`, and a note that `gh` is missing

### Requirement: Cache of pull requests
WHEN a client asks for the runs of a project within 60 seconds after the server read the pull requests of that project, the server SHALL use the earlier result and SHALL NOT run `gh` again. The server SHALL read Git again for each request.

#### Scenario: Two requests in 60 seconds
- **WHEN** a client asks for the runs of a project two times in 10 seconds
- **THEN** the server runs `gh` one time and reads Git two times

### Requirement: Recent merges
WHERE `gh` is available, the server SHALL give the pull requests of the project that merged in the last 24 hours, with the number, the title and the time of the merge.

#### Scenario: Merged today
- **WHEN** #112 merged 3 hours before the request
- **THEN** the reply lists #112 with its title and the time of its merge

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
WHEN each task of the changes of a run is ticked and a folder of those changes is still in `openspec/changes/` of the base, the server SHALL give the run the health `Stuck`.

#### Scenario: Done and not archived
- **WHEN** a run with no branch has 13 of 13 tasks ticked and its folder is in `openspec/changes/` of the base
- **THEN** the run has the health `Stuck`

### Requirement: Drifting health
WHEN a run has no open pull request and has 3 or more commits, or 1,000 or more requirement lines, after its last delivery commit, the server SHALL give it the health `Drifting`.

#### Scenario: Requirements grow with no pull request
- **WHEN** a run has no open pull request and 4 commits after its last delivery commit, with 500 requirement lines
- **THEN** the run has the health `Drifting`

### Requirement: Idle health
WHEN a run has no commit after the base and no ticked task, or its last commit is older than 3 days, the server SHALL give it the health `Idle`.

#### Scenario: Not started
- **WHEN** a run with no branch has 0 of 15 tasks ticked
- **THEN** the run has the health `Idle`

#### Scenario: Old branch
- **WHEN** the last commit of a branch run is 5 days old and no other health applies
- **THEN** the run has the health `Idle`

### Requirement: Unavailable repository
IF the project folder is not a Git repository, or `git` fails, THEN the server SHALL give an unavailable reply with the reason, and SHALL NOT give a partial list of runs.

#### Scenario: Folder is not a repository
- **WHEN** a client asks for the runs of a project whose folder has no Git repository
- **THEN** the reply is unavailable with the reason that the folder is not a Git repository
