---
title: Web UI and projects
summary: Open Mission Control, register a project, choose a workspace and find the guide for your next task.
order: 1
---
# Web UI and projects

Open a project in the browser to plan work, review a change or explore its
documentation. Mission Control keeps your project list on this computer.
The [desktop window](desktop.md) uses the same list.

## Open Mission Control

```shell
mission-control web              # open the browser
mission-control web .            # add the current folder as a project, and open it
mission-control web --no-open    # only print the link
```

The first command starts the server, and a later one uses the server that runs.
The server continues in the background when the command and the terminal end.

Without a folder, `web` opens **Home**. It keeps the deepest registered checkout or plain
folder containing the current directory in context, or your last project if none matches.
You can [start setup](home.md#set-up-from-home) even with an empty project list.
For optional [setup suggestions](assist-setup.md), choose the sources
and read-only provider before sending a request.
To register the checkout you are in, run `mission-control web .`.

> [!WARNING]
> The link gives access to Mission Control, so do not share it. It works for 10
> minutes. A page that is open continues to work until you sign out or the server
> stops.

In an SSH session no browser opens, and the command only prints the link. The
environment variable `BROWSER` selects another browser.

## Choose a task

Press `1` for **Home**. The selected assignment appears beside its details.
On a narrow screen, select a row to move to the details below the list.
You can [add a project](#add-a-project) whenever you are ready.

![Home with Today selected, the project filter beside the tabs and both repository setup actions](/assets/screenshots/home-today.png)

| I want to… | Start here |
| --- | --- |
| Find my next task or answer a review request | [Home, Today and My reviews](home.md) |
| Add a repository or link a checkout | [Add a project](#add-a-project) and [choose a workspace](#choose-your-workspaces) |
| Install Mission Control skills and factory tooling in a repository | [Set up from Home](home.md#set-up-from-home) or [resume setup in a terminal](project-commands.md#resume-setup) |
| Explore a capability or edit a product | [Products and capabilities](products.md) |
| See the milestones and link the work that moves them | [Roadmaps and milestones](planning.md) |
| Report a problem and check a delivered change | [Feedback and trials](improvement-workbench.md) |
| Check a stage, a gate or a score | [Workflows and scoring](workflows-and-scoring.md) |
| Read a design or leave a comment | [Read and review documents](review-documents.md) |
| Investigate a rule or a validation problem | [Workspace checks](workspace-checks.md) |
| Find out why a workspace read is waiting | [Inspect running processes](#inspect-running-processes) |
| Start or resume an agent conversation | [Agent sessions](agent-sessions.md) |
| Manage projects, runs and products from a shell | [Project commands](project-commands.md) |

## Find your way with the strip

The strip keeps its width across views. A divider follows **Knowledge**.
Point at an icon for its name and number. Press the number to switch views
unless you're typing or using a dialog.

| Key | Area | What you can do |
| --- | --- | --- |
| `1` | **Home** | Switch between **Today** and **My reviews**. The badge counts pending requests in your scope. |
| `2` | **Intents** | Select a project and open its **Plan** board. |
| `3` | **Agents** | Find a session in the current workspace or start a conversation. |
| `4` | **Delivery** | Select a run and switch between **Build** and **Review**. |
| `5` | **Knowledge** | Open **Data Dictionary**, **Knowledge Base** or **Rules**. |
| `6` | **Linked Data** | Browse the Product catalog, the capabilities and the roadmap. |
| `7` | **Processes** | Open [Automation](automation.md), **Workflow** or **Improvements**. Demos start on **Workflow**. |
| `8` | **People** | [Find people, teams, roles and product owners](people.md) across projects. |

At the bottom, **Account** shows initials from your `gh` login, Git name or
user name. Switching profiles changes only the initials and profile details.
Use **My profile and identities** to [link GitHub](home.md#connect-your-own-account),
**My teams** to manage memberships or [Default persona](home.md#switch-today-personas)
to change your Home view. [**Sign out**](#sign-out) is at the end of the menu.
Home also has **Stop Mission Control** above Account.

**Delivery** remembers your last view. Focus the switch in the top bar
and press Left or Right to move between **Build** and **Review**.
Open [Delivery checks](review-documents.md#delivery-checks) in **Review**
to see what blocks a change.

Press `3` for [Sessions](agent-sessions.md). The **Agents** button in the top bar
opens the drawer while you work elsewhere. In Agents it focuses the session search.

### Show or hide names in the sidebar

1. Open **Settings** at the bottom of the strip. Scroll inside it if needed.
2. Under **Application**, choose **Appearance & Layout**.
3. Under **Sidebar**, preview **Icons only** or restore **Icons and names**.
   The strip changes immediately.
4. Press `Esc` to return. Your project list keeps its width.

![Delivery stays selected while the Sidebar examples show Icons and names and Icons only in the dark Halloween scheme](/assets/screenshots/appearance-layout.png)

When you leave Zen or Reading, the strip returns with your chosen layout.
Your browser remembers it across reloads unless it blocks storage.

### Change the colors

Open **Settings → Appearance & Layout** or select the Mission Control logo.
Use `Tab` and `Space` to preview a swatch. A checkmark identifies your
selection. The browser remembers these choices independently.

- **Color Scheme** offers Moonrockz, Minimal, Halloween, Cobalt, Emerald,
  Monokai, GitHub, VS Code and Claude Code. If you used Warm Editorial,
  you start with Claude Code to keep the warm colors.
- **Appearance** follows your device with **System** or stays **Light** or **Dark**.
- **Contrast** starts on **System** and follows changes to your device's
  contrast preference. Choose **Standard** for the usual colors or **High**
  for stronger borders and focus outlines. Windows contrast themes can
  override the app colors.

### Make room with Zen

Choose **Zen** in the top bar to hide the sidebars, navigation strip and
bottom panel. On the Plan board you can still switch views and open a
reading packet. Choose **Exit Zen** or press `Esc` to bring your panels back.

![Plan board in Zen with the view switcher above the lanes and Exit Zen at the top right](/assets/screenshots/zen-board.png)

### Read a document or listen to it

Open a Markdown document in **Knowledge Base** or **Review** and choose **Reading**.
You can do this from Zen, too. Reading shows the document as a read-only
article. Your choice of **Structured**, **Preview** or **Source** stays in
place for when you return.

![Reading a proposal with Contents, Read aloud and text controls above the article and progress below the diagram](/assets/screenshots/reading-mode.png)

- Open **Contents** to jump to a heading. Use **Text** to change the typeface,
  size or line width. The bottom bar shows your progress and takes you to
  the previous or next document in the list.
- Choose **Read aloud** to start at the first passage in view. The highlight
  follows the voice. The controls stay at the top as you scroll. Pause,
  resume, skip a section or stop there. Select **1x** to change the speed.
- Press `Esc` to close an open menu first. Press it again to leave Reading
  and stop playback. If you started in Zen, one more `Esc` restores the workspace.

Reading opens silently. Under **Settings → Reading & Narration**, you can
turn on voice narration and choose a voice. The browser remembers your
speed and voice preferences. If speech is unavailable, you can still read
and navigate the document.

### Find a command

Use **Find** in the Home toolbar or press Ctrl+K (Cmd+K on macOS).
If you're in Reading, exit it first. Type part of a project name or command,
then press `Enter`.

![Mission Control command palette open over the Plan board showing the Add project command](/assets/screenshots/command-palette.png)

In the regular workspace layout, press Ctrl+B (Cmd+B on macOS) to hide
or show the primary sidebar. Home uses the whole canvas. When you return to a workspace, the
sidebar keeps its width and visibility.

## Open a workflow from Plan

**Plan** has three views, **Board**, **Intents** and **Specifications**.
Select the workflow name above them to [inspect a stage in Processes](workflows-and-scoring.md#inspect-a-stage-in-processes).
Switch diagrams without changing the selected work. **Navigate Back** returns
to the view you left.

To report a problem with a stage, select it and choose **Add feedback**.
Check the workflow and stage names in **Where you noticed it**. You can
edit them before you [save your feedback](improvement-workbench.md#follow-feedback-to-a-delivered-build).

## Add a project

Add a folder from a terminal or from the page. The list is the same, and each
open page shows a change at once.

![Plan board with the project in the sidebar and the workflow name above the stage lanes](/assets/screenshots/intent-plan.png)

| Where | Path that it accepts |
| --- | --- |
| `mission-control project add FOLDER`, `mission-control web FOLDER` | a complete path, or a relative path from the current folder, such as `.` or `../docs` |
| **Add project…** in the page | a complete path only, such as `/home/ana/docs` or `C:\code\docs` |

You must type or paste the path in the page. A browser does not give a page the
path of a folder that you pick, so the dialog has no button for this. Only the
[desktop window](desktop.md) has one. On Windows, you can paste the result of
**Copy as path** with its quotation marks.

## Choose your workspaces

Adding a folder inside a Git checkout registers that checkout in this instance.
Your other worktrees stay out of the sidebar until you add them. A plain folder
has one workspace. A bare repository can start with none.

1. In the sidebar, focus the project or point at its card. Choose **Add workspace…**.
2. Paste the absolute path of an existing checkout. To pick from Git instead,
   leave the path blank and choose **Discover checkouts and branches**.
3. Select a checkout, or select a local branch and enter a new folder for it.
   Choose **Add workspace**. Check the active branch in the sidebar.

![Add workspace dialog with the existing checkout folder field and the option to discover checkouts and branches](/assets/screenshots/workspace-add.png)

**Forget workspace** removes the registration and keeps your files, including
uncommitted changes. **Delete** removes a linked worktree from disk. The
primary checkout and the current default are protected. Open another workspace
first if the one you want to delete is the default.

### Use the terminal

For a project called `payments`, add an existing checkout, then copy its
workspace ID from the list. Replace `WORKSPACE_ID` with that ID to forget it.

```shell
mission-control workspace add payments ../payments-billing
mission-control workspace list payments
mission-control workspace list payments --format jsonl
mission-control workspace forget payments/WORKSPACE_ID
```

If Git cannot read the repository, use the remembered ID to forget a missing
checkout. If the server does not recognize a command, upgrade and restart the
instance with the matching version.

### Choose what to keep after an upgrade

In **Choose workspaces**, select the checkouts you want and choose **Save
selection**. Cancel to decide later when you reopen the project. Until you
confirm, the old list is only a set of suggestions.

The first save keeps the old instance file as `projects.toml.v1` next to
`projects.toml`. To roll back, stop the instance, keep a copy of the new
file, restore the backup as `projects.toml` and start the old version.
Registrations made since the upgrade are only in the new file.

### When data refreshes

Intents opens the board first. Open Build for workflow scores, Review for
comments, and Knowledge for its selected collection. A blank count can mean
the view has yet to load. Returning to a recent checkout can show the previous
board while Mission Control checks for edits. Return to the browser tab or
reload the page to pick up changes from another editor.

## Inspect running processes

Open **Diagnostics** in the status bar and select **Activity**. Scroll the
servers and clients on the left or the processes on the right. The other
list stays in place.

![Activity shows the current server and two browser clients on the left and a ready analysis worker on the right](/assets/screenshots/diagnostics-activity.png)

In a narrow panel, select **Processes** to check the worker queue. Select
**Servers & clients** to return to the server list. Both buttons stay above
the list as you scroll.

![Narrow Activity panel with Processes selected above the queue counts and the worker in slot 0](/assets/screenshots/diagnostics-activity-narrow.png)

Under **Processes on this server**, look at the queue and the analysis
worker in each slot. A slot can stay in the pool after its child process exits.
An **Elastic** pool can add a slot for another workspace. **Active** counts
slots in the pool and **live** counts worker processes. The revision changes
when a slot joins or leaves.

**Queued** counts calls waiting for a worker. **Blocked** counts callers
waiting for room in the queue. **Refused** and **expired** count calls the
pool turned away or that ran out of time since the pool started.

| What you see | What it means |
| --- | --- |
| **Idle** with no PID | The next read can start a child. |
| **Ready** | The child has finished starting and has no active call. An elastic spare can retire before the idle timeout. |
| **Busy** | Check the operation, elapsed time and priority. Two reads with the same workspace code refer to the same workspace. |
| **Backoff** | The supervisor waits before another start attempt. The retry time is an estimate. |
| **Restart limit reached** | Check the server log for repeated failures before you retry. |

The list also shows Claude Code and Codex processes while they run hosted
turns. If analysis runs in the server process, there is no separate worker PID.
A workspace code hides the folder name. To check memory or CPU use, look up
the process ID (PID) in your system monitor.

Activity samples processes about every 2.5 seconds while the tab is visible.
Short calls can finish between samples. Select **Events** to find completed
calls, or **Refresh** to retry an unavailable sample and update the list of
servers and clients.

## See and stop the server

```shell
mission-control status    # the servers that run, with their addresses
mission-control stop
```

**Stop Mission Control** in the page also stops the server. The projects stay in
the list. After the next start, use a new link: the old pages do not work.

To run the server in a terminal and not in the background, use `serve`. It prints
a link and opens no browser. Ctrl+C stops it.

```shell
mission-control serve
```

## Sign out

Sign out when another person will use this browser or window.

1. Save your work. Text that you did not save is lost.
2. Open **Account** at the bottom of the strip. The end of the menu names the
   instance that you use.
3. Choose **Sign out**, and confirm.

You can also press Ctrl+K (Cmd+K on macOS) and search for **Sign out**.

All tabs of this browser that show the instance sign out. Every link of the
instance stops working too, also one that you did not open yet. If a GitHub
identity link was not confirmed, start it again.

These continue:

- Your other browsers, the desktop window and the command line stay signed in.
- The server runs, and so do your agent sessions.
- The browser keeps your display choices, such as the colors.

To come back, run `mission-control web` and use the new link. In the desktop app,
[close the window and start the app again](desktop.md#sign-out-of-the-window).

## Separate copies

An instance is one copy of Mission Control. It has its own server, login and
project list. The option `--instance` selects it, and then the environment
variable `MISSION_CONTROL_INSTANCE`. Without them, a command uses the instance of
its release channel, which is `stable` for a normal release and for a build from
the repository.

| Instance | Port |
| --- | --- |
| `stable` | 3090 |
| `insiders` | 3091 |
| `nightly` | 3092 |
| `dev` | 3093 |
| another name, such as `review-42` | a free port |

```shell
mission-control web --instance review-42
mission-control stop --instance review-42
```

A name has 1 to 32 lower-case letters, digits and hyphens, and starts with a
letter. `status` shows all instances, unless you give `--instance`.

If another program uses the port, the command says so and stops. Then select
another port with `--port 4000`, or a free one with `--port 0`. Only `web` and
`serve` have this option. The server of the
desktop app takes a free port itself when another program uses the fixed one.

### Files

The files of an instance are in `instances/<name>` below the base folder. Only
your user can read them.

| System | Base folder |
| --- | --- |
| Windows | `%LOCALAPPDATA%\moonrockz\mission-control` |
| macOS | `~/Library/Application Support/moonrockz/mission-control` |
| Linux | `$XDG_DATA_HOME/moonrockz/mission-control`, or `~/.local/share/moonrockz/mission-control` |

| File | Content |
| --- | --- |
| `projects.toml` | the project list |
| `setup.json` | Your Individual if you chose one, linked GitHub IDs and logins, default persona, skipped steps, and the Config DB records and links you save for this instance. The CLI and Home use the same file. Keep it private. |
| `setup.before-version-4.json` | The setup file from before an upgrade, if you had one. Keep it private. |
| `server.json` | the port, the version and the secret of the server that runs. Do not share it. |
| `server.log` | the output of the last start in the background |
| `server.lock` | nothing. The server locks it, so an instance has one server only. |
| `github-store.lock` | An empty file that keeps credential saves and cleanup in order across restarts. |

The desktop app of an instance is in `desktop/<name>` below the base folder, if you
[installed one](desktop.md). The log of these installations is in `logs`.

### Upgrade or recover your setup

Before upgrading, stop the instance and back up `setup.json`. Opening Account
leaves an earlier file unchanged. The first save writes version 4 offline and
keeps your Account ID, directory, relationships, GitHub links and saved
credentials. A start that removes an old saved credential also writes version 4.

Mission Control keeps the earlier file as `setup.before-version-4.json` in the
same folder. Keep that copy private too.

GitHub link changes save alongside their history (preserving numeric IDs after
disconnect). If a save conflicts or fails, reopen Account to review current
settings.

If the file is damaged when an instance starts, Mission Control cannot know who
may use the instance. It opens no view and refuses each command until you repair
the file. You can still run `mission-control status` and `mission-control stop`.
Stop the instance, copy the damaged file, and then restore a backup.

An earlier release cannot read version 4. It refuses the file and leaves it
unchanged. To go back to the release that you upgraded from:

1. Disconnect each GitHub link that has a saved credential. The earlier release
   cannot find credentials that you saved after the upgrade.
2. Stop the instance and move `setup.json` to a safe place.
3. Rename `setup.before-version-4.json` to `setup.json`.

You lose the changes that you saved after the upgrade. A release before that one
can refuse the renamed file: release 0.18 cannot read version 3, for example.
Never edit the version field by hand.

### Before you move an instance or change its store

Disconnect saved credentials and [finish cleanup](home.md#keep-or-remove-a-github-credential)
in the original instance. A backup of `setup.json` alone cannot restore a credential.

### Use another base folder

`MISSION_CONTROL_HOME` is the complete path of another base folder. Use it for a
trial that must not change your projects. With `--port 0`, the trial also does not
need the port of your own server.

```shell
MISSION_CONTROL_HOME=/tmp/mission-control-trial mission-control web --port 0
MISSION_CONTROL_HOME=/tmp/mission-control-trial mission-control stop
```

In PowerShell:

```text
$env:MISSION_CONTROL_HOME = "$env:TEMP\mission-control-trial"
mission-control web --port 0
mission-control stop
Remove-Item Env:MISSION_CONTROL_HOME
```

Each command needs the same value. Without it, `stop` stops your own server.

## Attestations and feature flags

Open **Settings → Attestations** to verify, record, host-sign, and revoke
commit- and release-bound attestations against
`origin/main:.config/mission-control-signers` (keys stay on your host via
`ssh-keygen -Y sign`, never in browser memory):

![Settings with an empty attestation list and a form to record a host signature](/assets/screenshots/settings-attestations.png)

Open **Settings → Feature Flags** to inspect the resolved runtime channel,
evaluate flags, enable attestation-backed rollouts, or trigger a **Kill
Switch** without rebuilding:

![Settings with a target channel, a minimum version and an option to require a verified attestation](/assets/screenshots/settings-feature-flags.png)

## Next steps

- [Choose a persona in Account](home.md#switch-today-personas) to put the work you care about first.
- [List project runs from a terminal](project-commands.md#list-the-runs-of-a-project) or [open the desktop window](desktop.md#open-the-window).
