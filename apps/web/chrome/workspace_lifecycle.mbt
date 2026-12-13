// Pure views for Git worktree lifecycle modal dialogs, primary sidebar card
// hover detail popover, and sibling hover quick-action overlays
// (workspace-lifecycle-ui: UI-1, UI-3).

///|
fn workspace_position_detail(workspace : @app.Workspace) -> String {
  match workspace.folder {
    Missing => "Folder missing on disk"
    Present =>
      match workspace.position {
        Unversioned => "Plain folder (no Git repository)"
        Unborn(line~) => "Branch \{line} (unborn — no commits yet)"
        OnLine(line~, revision~) => "Branch \{line} · \{revision.short()}"
        Detached(revision~) => "Detached HEAD · \{revision.short()}"
      }
  }
}

///|
fn clean_popover_snippet(raw : String) -> String {
  raw
  .trim()
  .to_owned()
  .replace_all(old="`", new="")
  .replace_all(old="**", new="")
}

///|
fn packet_doc_popover_view(
  popover : @state.SidebarHoverPopover,
  doc : @app.WirePacketDocument,
  step_label : String,
) -> @html.Html {
  let (role_mod, chip_label) = match doc.role {
    Proposal => ("role-proposal", "Intent")
    Design => ("role-design", "Arch")
    RequirementsSpecification(Proposed) => {
      let n = doc.requirements.length()
      ("role-spec", if n > 0 { "Spec · \{n}" } else { "Spec" })
    }
    RequirementsSpecification(Current) => {
      let n = doc.requirements.length()
      ("role-spec", if n > 0 { "\{n} req" } else { "Current" })
    }
    Tasks => {
      let total = doc.tasks.length()
      if total > 0 {
        let done = doc.tasks.iter().filter(t => t.completed).count()
        (
          if done == total {
            "role-tasks-done"
          } else {
            "role-tasks"
          },
          "\{done}/\{total}",
        )
      } else {
        ("role-tasks", "Checklist")
      }
    }
    Custom(_) => ("role-custom", "Doc")
  }
  let snippet = clean_popover_snippet(doc.summary)
  let summary_node = if !snippet.is_empty() {
    @html.div(class="mc-popover-context", snippet)
  } else {
    @html.nothing
  }
  let mut scenario_count = 0
  for req in doc.requirements {
    scenario_count += req.scenarios.length()
  }
  let chips : Array[@html.Html] = []
  if !step_label.is_empty() {
    chips.push(@html.span(class="mc-popover-chip", step_label))
  }
  let line_count = doc.source_lines.length()
  if line_count > 0 {
    chips.push(@html.span(class="mc-popover-chip", "\{line_count} lines"))
  }
  if !doc.requirements.is_empty() {
    let n = doc.requirements.length()
    let noun = if n == 1 { "requirement" } else { "requirements" }
    chips.push(@html.span(class="mc-popover-chip", "\{n} \{noun}"))
  }
  if scenario_count > 0 {
    let noun = if scenario_count == 1 { "scenario" } else { "scenarios" }
    chips.push(@html.span(class="mc-popover-chip", "\{scenario_count} \{noun}"))
  }
  let detail_section : @html.Html = if !doc.tasks.is_empty() {
    let total = doc.tasks.length()
    let done = doc.tasks.iter().filter(t => t.completed).count()
    let pct = done * 100 / total
    let complete = done == total
    let next_open = doc.tasks.iter().find_first(t => !t.completed)
    @html.div(style=["display:flex;flex-direction:column;gap:0.3rem"], [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;font-size:0.72rem;color:var(--rui-muted-foreground);font-variant-numeric:tabular-nums",
        ],
        [
          @html.span("\{done} of \{total} tasks complete"),
          @html.span("\{pct}%"),
        ],
      ),
      @html.div(class="mc-out-progress-track", [
        @html.div(
          class=if complete {
            "mc-out-progress-fill done"
          } else {
            "mc-out-progress-fill"
          },
          style=["width:\{pct}%"],
          @html.nothing,
        ),
      ]),
      match next_open {
        Some(task) =>
          @html.div(
            class="mc-popover-req-item",
            "Next: \{clean_popover_snippet(task.label)}",
          )
        None => @html.div(class="mc-popover-req-item", "All tasks completed.")
      },
    ])
  } else if !doc.requirements.is_empty() {
    let preview : Array[@html.Html] = []
    let limit = if doc.requirements.length() < 3 {
      doc.requirements.length()
    } else {
      3
    }
    for i = 0; i < limit; i = i + 1 {
      let r = doc.requirements[i]
      preview.push(
        @html.div(class="mc-popover-req-item", [
          @html.span(class="mc-popover-req-num", "R\{i + 1}"),
          @html.span(class="mc-cut", r.title),
        ]),
      )
    }
    if doc.requirements.length() > 3 {
      let more = doc.requirements.length() - 3
      preview.push(
        @html.div(class="mc-popover-req-more", "+\{more} more requirements"),
      )
    }
    @html.div(class="mc-popover-req-list", preview)
  } else {
    @html.nothing
  }
  @html.aside(
    id="mc-sidebar-hover-popover",
    class="mc-sidebar-popover",
    style=["left:\{popover.left_px}px", "top:\{popover.top_px}px"],
    attrs=@html.Attrs::build().role("tooltip").aria_label("Document details"),
    [
      @html.div(class="mc-popover-header", [
        @html.strong(class="mc-popover-title", doc.title),
        @html.div(class="mc-popover-badges", [
          @html.span(class="mc-doc-role-chip \{role_mod}", chip_label),
        ]),
      ]),
      @html.div(class="mc-popover-path", doc.path),
      summary_node,
      detail_section,
      if !chips.is_empty() {
        @html.div(class="mc-popover-metrics", chips)
      } else {
        @html.nothing
      },
    ],
  )
}

///|
/// Renders the floating detail popover outside sidebar/packet scroll containers
/// so it is never clipped and never intercepts pointer clicks.
fn sidebar_hover_popover_view(model : Model) -> @html.Html {
  guard model.dialog is NoDialog &&
    model.settings is Closed &&
    !(model.diagnostics.open && model.diagnostics.is_maximized()) else {
    return @html.nothing
  }
  guard model.sidebar_hover is Some(popover) else { return @html.nothing }
  match popover.target {
    HoveredPacketDoc(idx) => {
      guard model.perspective == Review else { return @html.nothing }
      guard model.active_live_intent() is Some(intent) else {
        return @html.nothing
      }
      guard model.selected_live_intent_item(intent) is Some(item) else {
        return @html.nothing
      }
      guard item.packet.documents.get(idx) is Some(doc) else {
        return @html.nothing
      }
      let total = item.packet.documents.length()
      return packet_doc_popover_view(
        popover,
        doc,
        "Step \{doc.step} of \{total}",
      )
    }
    HoveredCurrentSpec(idx) => {
      guard model.perspective == Review else { return @html.nothing }
      guard model.active_live_intent() is Some(intent) else {
        return @html.nothing
      }
      guard intent.specs.get(idx) is Some(doc) else { return @html.nothing }
      let total = intent.specs.length()
      return packet_doc_popover_view(
        popover,
        doc,
        "Spec \{idx + 1} of \{total}",
      )
    }
    _ => ()
  }
  let (title, badge_text, path, position_text, ws_opt) : (
    String,
    String,
    String,
    String,
    @app.Workspace?,
  ) = match popover.target {
    HoveredProject(pid) => {
      guard model.projects.unwrap_or([]).iter().find_first(p => p.id == pid)
        is Some(project) else {
        return @html.nothing
      }
      let ws = if model.open_id() == Some(pid) {
        model.active_workspace_value()
      } else {
        match model.workspace_load(pid) {
          Some(Ready(Populated(set))) => Some(set.default_workspace())
          _ => None
        }
      }
      let backend_label = if project.backend == @app.BackendId::git() {
        "Git"
      } else {
        "Folder"
      }
      let pos = match ws {
        Some(w) => workspace_position_detail(w)
        None =>
          match project.folder {
            Present =>
              if project.backend == @app.BackendId::git() {
                "Git repository"
              } else {
                "Plain folder"
              }
            Missing => "Folder missing on disk"
          }
      }
      (
        project.title.to_string(),
        backend_label,
        match ws {
          Some(w) => w.path
          None => project.path
        },
        pos,
        ws,
      )
    }
    HoveredWorkspace(pid, wid) => {
      guard model.workspace_load(pid) is Some(Ready(Populated(set))) else {
        return @html.nothing
      }
      guard set.get(wid) is Some(ws) else { return @html.nothing }
      let badge = if model.is_default_workspace(pid, wid) {
        "Default"
      } else {
        "Worktree"
      }
      (
        ws.name.to_string(),
        badge,
        ws.path,
        workspace_position_detail(ws),
        Some(ws),
      )
    }
    HoveredPacketDoc(_) | HoveredCurrentSpec(_) => return @html.nothing
  }
  let (grade_opt, summary_opt) = match ws_opt {
    Some(ws) => live_sidebar_telemetry(model, ws)
    None => (None, None)
  }
  let mounts_opt = ws_opt.bind(ws => {
    live_available_mounts(model.sources_load(ws.id))
  })
  let specs_count = match
    ws_opt.bind(ws => {
      match model.intent_load(ws.id) {
        Ready(intent) => Some(intent.specs.length())
        _ => None
      }
    }) {
    Some(n) => n
    None => 0
  }
  let grade_pill = match grade_opt {
    Some(g) => @html.span(class=grade_class(g), "Grade \{g.label()}")
    None => @html.nothing
  }
  let telemetry_chips : Array[@html.Html] = []
  match summary_opt {
    Some(s) => {
      if s.in_flight > 0 {
        telemetry_chips.push(
          @html.span(class="mc-popover-chip", [
            @assets.decorative_icon(Layers, size=Xs),
            @html.text("\{s.in_flight} active"),
          ]),
        )
      }
      if s.open_warnings > 0 {
        telemetry_chips.push(
          @html.span(class="mc-popover-chip warn", [
            @assets.decorative_icon(Warning, size=Xs),
            @html.text("\{s.open_warnings} warn"),
          ]),
        )
      }
    }
    None => ()
  }
  if specs_count > 0 {
    let noun = if specs_count == 1 { "spec" } else { "specs" }
    telemetry_chips.push(
      @html.span(class="mc-popover-chip", "\{specs_count} \{noun}"),
    )
  }
  match mounts_opt {
    Some(n) if n > 0 => {
      let noun = if n == 1 { "mount" } else { "mounts" }
      telemetry_chips.push(
        @html.span(class="mc-popover-chip", [
          @assets.decorative_icon(Link, size=Xs),
          @html.text("\{n} \{noun}"),
        ]),
      )
    }
    _ => ()
  }
  let active_context = match summary_opt {
    Some(s) if !s.active_item_title.is_empty() =>
      @html.div(class="mc-popover-context", s.active_item_title)
    _ => @html.nothing
  }
  @html.aside(
    id="mc-sidebar-hover-popover",
    class="mc-sidebar-popover",
    style=["left:\{popover.left_px}px", "top:\{popover.top_px}px"],
    attrs=@html.Attrs::build()
      .role("tooltip")
      .aria_label("Workspace details for \{title}"),
    [
      @html.div(class="mc-popover-header", [
        @html.strong(class="mc-popover-title", title),
        @html.div(class="mc-popover-badges", [
          @html.span(class="mc-popover-kind", badge_text),
          grade_pill,
        ]),
      ]),
      @html.div(class="mc-popover-pos", [
        match ws_opt {
          Some(ws) => @assets.position_icon(ws.position, size=Sm)
          None => @assets.decorative_icon(Folder, size=Sm)
        },
        @html.span(position_text),
      ]),
      @html.div(class="mc-popover-path", path),
      active_context,
      if telemetry_chips.is_empty() {
        @html.nothing
      } else {
        @html.div(class="mc-popover-metrics", telemetry_chips)
      },
    ],
  )
}

///|
/// Compact icon button inside a primary sidebar card's sibling hover-action overlay.
fn card_overlay_action_btn(
  action : Action,
  icon : @assets.Icon,
  model : Model,
  act : (Action) -> @cmd.Cmd,
  danger~ : Bool = false,
) -> @html.Html {
  let title = action.title()
  @html.button(
    type_="button",
    class=if danger {
      "mc-card-act-btn mc-card-act-danger"
    } else {
      "mc-card-act-btn"
    },
    title~,
    attrs=action_attrs(action, model).aria_label(title),
    on_click=act(action),
    @assets.decorative_icon(icon, size=Sm),
  )
}

///|
/// Sibling hover/focus quick-action overlay for a primary sidebar project card.
fn project_card_hover_actions(
  project : @app.Project,
  active_workspace : @app.Workspace?,
  expanded : Bool,
  model : Model,
  act : (Action) -> @cmd.Cmd,
) -> @html.Html {
  let buttons : Array[@html.Html] = []
  let is_git = project.backend == @app.BackendId::git()
  if is_git {
    buttons.push(
      card_overlay_action_btn(AddWorkspaceAction(project), Link, model, act),
    )
    buttons.push(
      card_overlay_action_btn(CreateWorkspaceAction(project), Plus, model, act),
    )
    if !expanded {
      match active_workspace {
        Some(ws) if ws.backend == @app.BackendId::git() => {
          buttons.push(
            card_overlay_action_btn(
              ForgetWorkspaceAction(project, ws),
              Close,
              model,
              act,
            ),
          )
          buttons.push(
            card_overlay_action_btn(
              RenameWorkspaceAction(project, ws),
              Pencil,
              model,
              act,
            ),
          )
          buttons.push(
            card_overlay_action_btn(
              ResetWorkspaceAction(project, ws),
              RotateCcw,
              model,
              act,
            ),
          )
        }
        _ => ()
      }
    }
  }
  buttons.push(
    card_overlay_action_btn(
      RemoveProject(project),
      Close,
      model,
      act,
      danger=true,
    ),
  )
  @html.div(
    class="mc-card-hover-actions",
    attrs=@html.Attrs::build()
      .role("group")
      .aria_label("Actions for \{project.title}"),
    buttons,
  )
}

///|
/// Sibling hover/focus quick-action overlay for a nested Git workspace card.
fn workspace_card_hover_actions(
  project : @app.Project,
  workspace : @app.Workspace,
  model : Model,
  act : (Action) -> @cmd.Cmd,
) -> @html.Html {
  guard workspace.backend == @app.BackendId::git() else { return @html.nothing }
  let buttons : Array[@html.Html] = if workspace.folder == Present {
    [
      card_overlay_action_btn(
        RenameWorkspaceAction(project, workspace),
        Pencil,
        model,
        act,
      ),
      card_overlay_action_btn(
        ResetWorkspaceAction(project, workspace),
        RotateCcw,
        model,
        act,
      ),
    ]
  } else {
    []
  }
  buttons.push(
    card_overlay_action_btn(
      ForgetWorkspaceAction(project, workspace),
      Close,
      model,
      act,
    ),
  )
  if model.can_delete(project, workspace) {
    buttons.push(
      card_overlay_action_btn(
        DeleteWorkspaceAction(project, workspace),
        Trash,
        model,
        act,
        danger=true,
      ),
    )
  }
  @html.div(
    class="mc-card-hover-actions",
    attrs=@html.Attrs::build()
      .role("group")
      .aria_label("Actions for \{workspace.name}"),
    buttons,
  )
}

///|
/// Modal dialog hosting Create, Rename, Reset, and Delete Git worktree forms.
fn workspace_lifecycle_dialog(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @rui.dialog(
    id=DialogElement::WorkspaceLifecycleElement.id(),
    closedby="closerequest",
    on_close=@cmd.Emit(_ => emit(DialogClosed(WorkspaceLifecycleElement))),
    attrs=@html.Attrs::build().aria_labelledby("ws-lifecycle-title"),
    style=["width:min(calc(100% - 2rem),32rem)"],
    match model.dialog {
      WorkspaceLifecycleDialog(state) =>
        workspace_lifecycle_form(state, model, emit)
      _ => @html.nothing
    },
  )
}

///|
fn workspace_lifecycle_error(phase : WorkspaceDialogPhase) -> @html.Html {
  match phase {
    WsRefused(text) =>
      @rui.field_error(
        id="ws-lifecycle-error",
        style=["overflow-wrap:anywhere"],
        text,
      )
    WsEditing | WsSubmitting(_) => @html.nothing
  }
}

///|
fn workspace_input_attrs(described_by_error : Bool) -> @html.Attrs {
  let base = @html.Attrs::build().spellcheck(false).autocapitalize("off")
  if described_by_error {
    base.aria_describedby("ws-lifecycle-error")
  } else {
    base
  }
}

///|
fn workspace_checkbox_attrs(busy : Bool, refused : Bool) -> @html.Attrs {
  let base = @html.Attrs::build().disabled(busy)
  if refused {
    base.aria_describedby("ws-lifecycle-error")
  } else {
    base
  }
}

///|
fn workspace_lifecycle_form(
  state : WorkspaceDialogState,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let busy = state.phase is WsSubmitting(_)
  let refused = state.phase is WsRefused(_)
  let connected = model.connection is Connected
  let error_node = workspace_lifecycle_error(state.phase)
  let on_submit = emit(WorkspaceDialogSubmitted)
  let membership_form = (
    title : String,
    fields : Array[@html.Html],
    submit : String,
  ) => {
    @html.form(on_submit~, [
      @rui.dialog_header(@rui.dialog_title(id="ws-lifecycle-title", title)),
      @html.div(
        style=[
          "display:grid;gap:.65rem;max-height:55vh;overflow:auto;overflow-wrap:anywhere;padding:.25rem",
        ],
        fields,
      ),
      error_node,
      @rui.dialog_footer([
        @rui.button(
          type_="button",
          variant=Outline,
          on_click=emit(CloseDialog),
          "Cancel",
        ),
        if submit.is_empty() {
          @html.nothing
        } else {
          @rui.button(
            type_="submit",
            attrs=enabled_attrs(connected && !busy),
            if busy {
              "Saving…"
            } else {
              submit
            },
          )
        },
      ]),
    ])
  }
  match state.kind {
    ReadingChoices(_, _, _) =>
      membership_form("Reading workspace choices", [], "")
    Forget(_, ws, _) =>
      membership_form(
        "Forget workspace",
        [
          @html.p(
            "Remove this checkout from Mission Control? Your branch and files will stay on disk.",
          ),
          @html.p(style=[text_style], ws.path),
        ],
        "Forget workspace",
      )
    ReviewSaved(p, choices, paths) => {
      let fields = [
        @html.p(
          "Choose the checkouts to track for " +
          p.title.to_string() +
          ". Cancel to decide later.",
        ),
      ]
      for item in choices.paths {
        let opened = match item.opened {
          Some(time) =>
            " · Last opened " + @state.clock_text(time, model.utc_offset)
          None => ""
        }
        fields.push(
          @html.label(class="mc-checkbox-row", [
            @html.input(
              input_type=Checkbox,
              checked=paths.contains(item.path),
              attrs=workspace_checkbox_attrs(busy, refused),
              on_change=@cmd.Emit(_ => emit(ToggleSaved(item.path))),
            ),
            @html.span(item.path + opened),
          ]),
        )
      }
      membership_form("Choose workspaces", fields, "Save selection")
    }
    Register(project, choices, path, branch, _) => {
      let fields = []
      if branch is Some(b) {
        fields.push(@html.p("Check out " + b.name + " in a new folder."))
        fields.push(
          @rui.button(
            type_="button",
            variant=Outline,
            on_click=emit(ChooseLocalBranch(None)),
            "Choose another checkout",
          ),
        )
      }
      fields.push(
        @rui.field([
          @rui.field_label(
            for_=workspace_dialog_primary_input_id,
            if branch is Some(_) {
              "New checkout folder"
            } else {
              "Existing checkout folder"
            },
          ),
          @rui.input(
            id=workspace_dialog_primary_input_id,
            value=path,
            required=true,
            read_only=busy,
            auto_complete="off",
            placeholder="Absolute path",
            attrs=workspace_input_attrs(refused),
            on_input=@cmd.Emit(text => emit(WorkspaceDialogPathTyped(text))),
          ),
        ]),
      )
      if branch is None {
        fields.push(
          @rui.button(
            type_="button",
            variant=Outline,
            attrs=enabled_attrs(!busy && path.is_empty()),
            on_click=emit(BrowseCheckouts(project)),
            "Discover checkouts and branches",
          ),
        )
        if !choices.paths.is_empty() {
          fields.push(@html.p("Existing checkouts"))
        }
        for w in choices.paths {
          fields.push(
            @rui.button(
              type_="button",
              variant=Outline,
              attrs=enabled_attrs(!busy),
              style=[
                "white-space:normal;height:auto;text-align:left;overflow-wrap:anywhere",
              ],
              on_click=emit(ChooseCheckout(w)),
              w.branch.unwrap_or("Detached") + " · " + w.path,
            ),
          )
        }
        if !choices.branches.is_empty() {
          fields.push(@html.p("Local branches without a checkout"))
        }
        for b in choices.branches {
          fields.push(
            @rui.button(
              type_="button",
              variant=Outline,
              attrs=enabled_attrs(!busy),
              on_click=emit(ChooseLocalBranch(Some(b))),
              b.name,
            ),
          )
        }
      }
      membership_form("Add workspace", fields, "Add workspace")
    }
    CreateWorktree(project~, path~, branch~, start_point~) => {
      let path_invalid = refused && path.trim().is_empty()
      let branch_invalid = refused && branch.trim().is_empty()
      @html.form(on_submit~, [
        @rui.dialog_header(
          @rui.dialog_title(
            id="ws-lifecycle-title",
            "Create worktree workspace",
          ),
        ),
        @html.p(
          style=[
            text_style, "font-size:0.8125rem;margin-bottom:0.5rem;overflow-wrap:anywhere",
          ],
          "Create a new linked Git worktree for \{project.title}.",
        ),
        @html.div(style=["display:flex;flex-direction:column;gap:0.75rem"], [
          @rui.field(invalid=path_invalid, [
            @rui.field_label(
              for_=workspace_dialog_primary_input_id,
              "Worktree folder path",
            ),
            @rui.input(
              id=workspace_dialog_primary_input_id,
              value=path,
              read_only=busy,
              required=true,
              invalid=path_invalid,
              autofocus=true,
              auto_complete="off",
              placeholder="Absolute path",
              on_input=@cmd.Emit(text => emit(WorkspaceDialogPathTyped(text))),
              attrs=workspace_input_attrs(refused),
              style=["font-family:var(--mc-mono)"],
            ),
            @rui.field_description(
              "Absolute path or path relative to the repository parent folder.",
            ),
          ]),
          @rui.field(invalid=branch_invalid, [
            @rui.field_label(for_="ws-create-branch", "Branch name"),
            @rui.input(
              id="ws-create-branch",
              value=branch,
              read_only=busy,
              required=true,
              invalid=branch_invalid,
              auto_complete="off",
              placeholder="feat/my-change",
              on_input=@cmd.Emit(text => emit(WorkspaceDialogBranchTyped(text))),
              attrs=workspace_input_attrs(refused),
              style=["font-family:var(--mc-mono)"],
            ),
          ]),
          @rui.field([
            @rui.field_label(
              for_="ws-create-start-point",
              "Start point (optional)",
            ),
            @rui.input(
              id="ws-create-start-point",
              value=start_point,
              read_only=busy,
              auto_complete="off",
              placeholder="HEAD",
              on_input=@cmd.Emit(text => {
                emit(WorkspaceDialogStartPointTyped(text))
              }),
              attrs=workspace_input_attrs(refused),
              style=["font-family:var(--mc-mono)"],
            ),
          ]),
          error_node,
        ]),
        @rui.dialog_footer([
          @rui.button(variant=Outline, on_click=emit(CloseDialog), "Cancel"),
          @rui.button(
            type_="submit",
            attrs=enabled_attrs(connected && !busy),
            if !connected {
              connection_text(model.connection)
            } else if busy {
              "Creating…"
            } else {
              "Create worktree"
            },
          ),
        ]),
      ])
    }
    RenameBranch(workspace~, new_branch~, ..) =>
      @html.form(on_submit~, [
        @rui.dialog_header(
          @rui.dialog_title(id="ws-lifecycle-title", "Rename workspace branch"),
        ),
        @html.p(
          style=[
            text_style, "font-family:var(--mc-mono);font-size:0.75rem;margin-bottom:0.5rem;overflow-wrap:anywhere",
          ],
          workspace.path,
        ),
        @html.div(style=["display:flex;flex-direction:column;gap:0.75rem"], [
          @rui.field(invalid=refused, [
            @rui.field_label(
              for_=workspace_dialog_primary_input_id,
              "New branch name",
            ),
            @rui.input(
              id=workspace_dialog_primary_input_id,
              value=new_branch,
              read_only=busy,
              required=true,
              invalid=refused,
              autofocus=true,
              auto_complete="off",
              on_input=@cmd.Emit(text => {
                emit(WorkspaceDialogNewBranchTyped(text))
              }),
              attrs=workspace_input_attrs(refused),
              style=["font-family:var(--mc-mono)"],
            ),
          ]),
          error_node,
        ]),
        @rui.dialog_footer([
          @rui.button(variant=Outline, on_click=emit(CloseDialog), "Cancel"),
          @rui.button(
            type_="submit",
            attrs=enabled_attrs(connected && !busy),
            if !connected {
              connection_text(model.connection)
            } else if busy {
              "Renaming…"
            } else {
              "Rename branch"
            },
          ),
        ]),
      ])
    ResetWorktree(workspace~, target~, hard~, ..) =>
      @html.form(on_submit~, [
        @rui.dialog_header(
          @rui.dialog_title(id="ws-lifecycle-title", "Reset workspace"),
        ),
        @html.p(
          style=[
            text_style, "font-family:var(--mc-mono);font-size:0.75rem;margin-bottom:0.5rem;overflow-wrap:anywhere",
          ],
          workspace.path,
        ),
        @html.div(style=["display:flex;flex-direction:column;gap:0.75rem"], [
          @rui.field(invalid=refused, [
            @rui.field_label(
              for_=workspace_dialog_primary_input_id,
              "Target ref (optional)",
            ),
            @rui.input(
              id=workspace_dialog_primary_input_id,
              value=target,
              read_only=busy,
              invalid=refused,
              autofocus=true,
              auto_complete="off",
              placeholder="HEAD",
              on_input=@cmd.Emit(text => emit(WorkspaceDialogTargetTyped(text))),
              attrs=workspace_input_attrs(refused),
              style=["font-family:var(--mc-mono)"],
            ),
            @rui.field_description(
              "Leave blank to reset to HEAD. Dirty trees require opting into hard reset.",
            ),
          ]),
          @html.label(class="mc-checkbox-row", [
            @html.input(
              id="ws-reset-hard",
              input_type=Checkbox,
              checked=hard,
              attrs=workspace_checkbox_attrs(busy, refused),
              on_change=@cmd.Emit(_ => emit(WorkspaceDialogHardToggled(!hard))),
            ),
            @html.span("Hard reset (discard uncommitted changes)"),
          ]),
          error_node,
        ]),
        @rui.dialog_footer([
          @rui.button(variant=Outline, on_click=emit(CloseDialog), "Cancel"),
          @rui.button(
            type_="submit",
            variant=if hard { Destructive } else { Default },
            attrs=enabled_attrs(connected && !busy),
            if !connected {
              connection_text(model.connection)
            } else if busy {
              "Resetting…"
            } else if hard {
              "Hard reset workspace"
            } else {
              "Reset workspace"
            },
          ),
        ]),
      ])
    DeleteWorktree(workspace~, force~, ..) =>
      @html.form(on_submit~, [
        @rui.dialog_header(
          @rui.dialog_title(id="ws-lifecycle-title", "Delete workspace"),
        ),
        @html.p(
          style=[text_style, "font-size:0.8125rem;margin-bottom:0.35rem"],
          "Remove peer worktree \"\{workspace.name}\" from disk? The main repository and its default workspace stay intact.",
        ),
        @html.p(
          style=[
            text_style, "font-family:var(--mc-mono);font-size:0.75rem;margin-bottom:0.5rem;overflow-wrap:anywhere",
          ],
          workspace.path,
        ),
        @html.div(style=["display:flex;flex-direction:column;gap:0.75rem"], [
          @html.label(class="mc-checkbox-row", [
            @html.input(
              id="ws-delete-force",
              input_type=Checkbox,
              checked=force,
              attrs=workspace_checkbox_attrs(busy, refused),
              on_change=@cmd.Emit(_ => emit(WorkspaceDialogForceToggled(!force))),
            ),
            @html.span("Force delete (discard uncommitted changes)"),
          ]),
          error_node,
        ]),
        @rui.dialog_footer([
          @rui.button(
            variant=Outline,
            autofocus=true,
            on_click=emit(CloseDialog),
            "Cancel",
          ),
          @rui.button(
            type_="submit",
            variant=Destructive,
            attrs=enabled_attrs(connected && !busy),
            if !connected {
              connection_text(model.connection)
            } else if busy {
              "Deleting…"
            } else {
              "Delete workspace"
            },
          ),
        ]),
      ])
  }
}
