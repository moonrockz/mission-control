///|
using @state {type RepositoryDraft, type RepositoryEvent}

///|
fn repository_action(
  model : Model,
  emit : @cmd.Emit[Msg],
  id : String,
  label : String,
  icon : @assets.Icon,
  target : @app.RepositoryTarget,
  description~ : String? = None,
) -> @html.Html {
  let attrs = @html.Attrs::build().id(id)
  @rui.button(
    variant=Outline,
    size=Sm,
    attrs=match description {
      Some(label) => attrs.aria_describedby(label)
      None => attrs
    },
    disabled=!(model.connection is Connected) || model.home_scope_locked(),
    on_click=emit(RepositoryChanged(Begin(target, id))),
    [@assets.decorative_icon(icon), @html.text(label)],
  )
}

///|
fn current_target(
  model : Model,
  project : @app.Project,
) -> @app.RepositoryTarget {
  let workspace = if model.open_id() == Some(project.id) {
    model.active_workspace_id()
  } else {
    None
  }
  Registered(project.id, workspace)
}

///|
fn repository_actions(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  if model.demo_project() is Some(p) {
    return @html.div(class="mc-repository-actions", [
      @html.strong(class="mc-repository-demo", "Orbit Calendar · Local demo"),
      repository_action(
        model,
        emit,
        "mc-reset-demo",
        "Reset demo",
        RotateCcw,
        ResetDemo(p.id),
      ),
      repository_action(
        model,
        emit,
        "mc-exit-demo",
        "Exit demo",
        Close,
        ExitDemo(p.id),
      ),
      @html.span(
        "Sample work only. Reviews, delivery and agent activity are simulated.",
      ),
    ])
  }
  let selected = match model.today_project {
    Some(id) => model.activity_projects().iter().find_first(p => p.id == id)
    None => model.open_project()
  }
  let target : @app.RepositoryTarget = match selected {
    Some(p) => current_target(model, p)
    None => Existing("")
  }
  @html.div(class="mc-repository-actions", [
    repository_action(
      model,
      emit,
      "mc-new-repository",
      "New repository",
      Plus,
      Demo("orbit-calendar"),
    ),
    repository_action(
      model,
      emit,
      "mc-existing-repository",
      "Set up existing repository",
      Folder,
      target,
    ),
  ])
}

///|
fn project_action(
  model : Model,
  project : @app.Project,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let label = "mc-setup-label-" + project.id.to_string()
  @html.div(class="mc-repository-actions", [
    @html.strong(id=label, project.title.to_string()),
    repository_action(
      model,
      emit,
      "mc-setup-" + project.id.to_string(),
      "Set up project",
      Settings,
      current_target(model, project),
      description=Some(label),
    ),
  ])
}

///|
fn repository_choice(
  hint : String,
  title : String,
  description : String,
  icon : @assets.Icon,
  selected : Bool,
  choose : @cmd.Cmd,
) -> @html.Html {
  @html.button(
    type_="button",
    class="mc-repository-choice",
    attrs=@html.Attrs::build()
      .aria_pressed(selected.to_string())
      .aria_describedby(hint)
      .aria_label(title),
    on_click=choose,
    [
      @html.span(class="flow", [
        @assets.decorative_icon(icon),
        @html.strong(title),
        @html.span(
          class="circle push",
          if selected {
            @assets.decorative_icon(Check)
          } else {
            @html.nothing
          },
        ),
      ]),
      @html.small(id=hint, description),
    ],
  )
}

///|
fn repository_option(
  hint : String,
  label : String,
  selected : Bool,
  change : @cmd.Cmd,
  detected : Bool?,
) -> @html.Html {
  @html.li([
    @html.label([
      @html.input(
        input_type=Checkbox,
        attrs=if detected is Some(_) {
          @html.Attrs::build().aria_describedby(hint)
        } else {
          @html.Attrs::build()
        },
        checked=selected,
        on_change=_ => change,
      ),
      @html.text(label),
    ]),
    match detected {
      Some(true) => @html.small(id=hint, class="key", "Found")
      Some(false) => @html.small(id=hint, "Not found")
      None => @html.nothing
    },
  ])
}

///|
fn repository_fields(
  model : Model,
  draft : RepositoryDraft,
  send : (RepositoryEvent) -> @cmd.Cmd,
) -> Array[@html.Html] {
  let fields : Array[@html.Html] = []
  let demo = draft.target is (Demo(_) | DemoCopy(_, _) | CopyPath(_))
  match draft.target {
    Demo(name) | Starter(name) => {
      fields.push(
        @html.label([
          @html.text("Repository name"),
          @html.input(
            value=name,
            maxlength=64,
            on_input=@cmd.Emit(text => send(EditTarget(text))),
          ),
        ]),
      )
      fields.push(
        @html.code(
          (if demo { "Local demos" } else { "Local repositories" }) +
          " / " +
          name,
        ),
      )
      fields.push(
        @html.div(class="mc-repository-choices", [
          repository_choice(
            "mc-repository-demo-hint",
            "Demo repository",
            "Explore a working example with linked sample data.",
            Play,
            demo,
            send(DemoMode(true)),
          ),
          repository_choice(
            "mc-repository-starter-hint",
            "Starter repository",
            "Start with a clean structure for your own work.",
            Repo,
            !demo,
            send(DemoMode(false)),
          ),
        ]),
      )
    }
    ResetDemo(_) | ExitDemo(_) => return fields
    _ => {
      let id = match draft.target {
        Registered(p, _) | DemoCopy(p, _) => Some(p)
        _ => None
      }
      let projects = model.activity_projects()
      let options = [
        @html.option(value="", selected=id is None, "Local path…"),
      ]
      for project in projects {
        options.push(
          @html.option(
            value=project.id.to_string(),
            selected=id == Some(project.id),
            project.title.to_string(),
          ),
        )
      }
      if !projects.is_empty() {
        fields.push(
          @html.label([
            @html.text("Project"),
            @html.select(
              on_change=@cmd.Emit(key => {
                let chosen = projects
                  .iter()
                  .find_first(p => p.id.to_string() == key)
                let target : @app.RepositoryTarget = match chosen {
                  Some(p) => current_target(model, p)
                  None => Existing("")
                }
                send(SelectProject(target))
              }),
              options,
            ),
          ]),
        )
      }
      match draft.target {
        Existing(path) | CopyPath(path) =>
          fields.push(
            @html.label([
              @html.text("Local path"),
              @html.input(
                value=path,
                maxlength=4096,
                on_input=@cmd.Emit(text => send(EditTarget(text))),
              ),
            ]),
          )
        Registered(project, selected) | DemoCopy(project, selected) => {
          let chosen = match model.workspace_load(project) {
            Some(Ready(Populated(set))) => {
              if set.length() > 1 {
                let choices = [
                  @html.option(
                    value="",
                    selected=selected is None,
                    "Choose a workspace…",
                  ),
                ]
                for workspace in set.workspaces() {
                  choices.push(
                    @html.option(
                      value=workspace.id.to_string(),
                      selected=selected == Some(workspace.id),
                      workspace.name.to_string() + " · " + workspace.path,
                    ),
                  )
                }
                fields.push(
                  @html.label([
                    @html.text("Workspace"),
                    @html.select(
                      on_change=@cmd.Emit(key => {
                        let workspace = set
                          .workspaces()
                          .iter()
                          .find_first(w => w.id.to_string() == key)
                          .map(w => w.id)
                        send(SelectProject(Registered(project, workspace)))
                      }),
                      choices,
                    ),
                  ]),
                )
              }
              match selected {
                Some(workspace) => set.get(workspace)
                None if set.length() == 1 => Some(set.default_workspace())
                None => None
              }
            }
            _ => None
          }
          if chosen is Some(workspace) {
            fields.push(@html.code(workspace.path))
          } else if draft.needs_workspace(model) || draft.phase is Failed(_) {
            fields.push(
              @html.p(
                "Choose a workspace, or select Local path under Project and enter the full path to its checkout.",
              ),
            )
          } else if projects.iter().find_first(p => p.id == project) is Some(p) {
            fields.push(@html.code(p.path))
          }
        }
        _ => ()
      }
      fields.push(
        @html.div(class="mc-repository-choices", [
          repository_choice(
            "mc-repository-guided-hint",
            "Guided setup",
            "Use what’s already here. Add only missing items.",
            Folder,
            !demo,
            send(DemoMode(false)),
          ),
          repository_choice(
            "mc-repository-copy-hint",
            "Demo copy",
            "Try sample work separately. No source files or settings are copied.",
            Layers,
            demo,
            send(DemoMode(true)),
          ),
        ]),
      )
    }
  }
  if demo {
    fields.push(
      @html.div([
        @html.h3("Orbit Calendar"),
        @html.ul(
          [
            "Product, team and roadmap", "Calendar reminder #42, OpenSpec and Knowledge",
            "Workflow, sample review and delivery history",
          ].map(text => {
            @html.li([@assets.decorative_icon(Check, size=Lg), @html.text(text)])
          }),
        ),
      ]),
    )
  } else if draft.needs_inspection() {
    fields.push(
      @html.p(
        "Inspect this checkout to see what’s already there. No files or registrations change.",
      ),
    )
  } else {
    let options = draft.options
    fields.push(
      @html.div([
        @html.h3(
          if draft.inspection is Some(_) {
            "Review your setup"
          } else {
            "Include in setup"
          },
        ),
        @html.ul([
          repository_option(
            "mc-repository-product-hint",
            "Product and team details",
            options.product,
            send(Product(!options.product)),
            draft.inspection.map(r => r.detected.product),
          ),
          repository_option(
            "mc-repository-knowledge-hint",
            "Knowledge base and data dictionary",
            options.knowledge,
            send(Knowledge(!options.knowledge)),
            draft.inspection.map(r => r.detected.knowledge),
          ),
          repository_option(
            "mc-repository-workflow-hint",
            "OpenSpec and workflow templates",
            options.workflow,
            send(Workflow(!options.workflow)),
            draft.inspection.map(r => r.detected.workflow),
          ),
        ]),
      ]),
    )
    if draft.inspection is Some(report) {
      fields.push(
        @html.details([
          @html.summary("Detected configuration and links"),
          repository_changes(report, preview=false),
        ]),
      )
    }
  }
  fields
}

///|
fn repository_changes(
  report : @app.RepositorySetupReport,
  preview~ : Bool,
) -> @html.Html {
  let paths = []
  for
    (verb, changes) in [
      ("Keep", report.keep),
      ("Add", report.add),
      ("Conflict", report.conflicts),
    ] {
    if !preview && verb == "Add" {
      continue
    }
    for change in changes {
      paths.push(
        @html.li([
          @html.strong(
            class=if verb == "Conflict" {
              "mc-repository-conflict"
            } else {
              "key"
            },
            verb,
          ),
          @html.span(change),
        ]),
      )
    }
  }
  @html.ul(class="mc-repository-paths", paths)
}

///|
fn repository_setup(
  model : Model,
  draft : RepositoryDraft,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let send = event => emit(RepositoryChanged(event))
  let title = match draft.target {
    ResetDemo(_) => "Reset demo"
    ExitDemo(_) => "Exit demo"
    _ if draft.phase is (Reviewed(_) | Applying) => "Review setup"
    Starter(_) | Demo(_) => "New repository"
    _ => "Set up existing repository"
  }
  let fields = [
    @html.div(class="head", [
      @html.div(class="crumb", [
        @assets.decorative_icon(House),
        @html.text("Home"),
        @assets.decorative_icon(ChevronRight),
        @html.text("Setup"),
      ]),
      @html.button(
        type_="button",
        attrs=@html.Attrs::build().disabled(draft.phase is Applying),
        on_click=send(Cancel),
        [@assets.decorative_icon(Close), @html.text("Cancel")],
      ),
    ]),
    @html.h1(
      id="mc-repository-heading",
      attrs=@html.Attrs::build().tabindex(-1),
      title,
    ),
  ]
  let lifecycle = draft.target is (ResetDemo(_) | ExitDemo(_))
  let actions = []
  match draft.phase {
    Reviewed(report) => {
      let warning = draft.switch_warning(model, report)
      if warning is Some(message) {
        fields.push(
          @html.p(
            class="mc-repository-conflict",
            attrs=@html.Attrs::build().role("alert"),
            message,
          ),
        )
      }
      fields.push(@html.h2(report.path))
      fields.push(repository_changes(report, preview=true))
      fields.push(
        @html.p(
          match draft.target {
            ResetDemo(_) =>
              "Start a fresh Orbit Calendar demo. Your previous files stay on this computer."
            ExitDemo(_) =>
              "Leave this demo and return to Today. Your files stay on this computer."
            Starter(_) =>
              "A local Git repository with no sample work or remote."
            Registered(_, _) | Existing(_) =>
              "Keep existing files, Git history and relationships."
            _ => "Sample activity stays local. No GitHub or AI requests."
          },
        ),
      )
      if !lifecycle {
        actions.push(
          @html.button(
            type_="button",
            class="plain",
            on_click=send(Back),
            "Back",
          ),
        )
      }
      actions.push(
        @html.button(
          type_="button",
          class="primary",
          attrs=@html.Attrs::build().disabled(
            warning is Some(_) ||
            !report.conflicts.is_empty() ||
            report.digest.is_empty(),
          ),
          on_click=send(Apply),
          match draft.target {
            ResetDemo(_) => "Confirm reset"
            ExitDemo(_) => "Confirm exit"
            _ => "Apply setup"
          },
        ),
      )
    }
    Applying => fields.push(status_line("Applying setup…"))
    _ => {
      fields.append(repository_fields(model, draft, send))
      if draft.phase is Failed(message) {
        fields.push(
          @html.p(
            id="mc-repository-error",
            class="mc-repository-conflict",
            attrs=@html.Attrs::build().role("alert").tabindex(-1),
            message,
          ),
        )
      }
      let inspecting = draft.needs_inspection()
      if draft.phase is (Reviewing | Inspecting) {
        actions.push(
          status_line(
            if inspecting {
              "Inspecting…"
            } else {
              "Reading changes…"
            },
          ),
        )
      } else {
        actions.push(
          @html.span(class="muted back", "No changes until you confirm."),
        )
        actions.push(
          @html.button(
            type_="button",
            class="primary",
            attrs=@html.Attrs::build().disabled(
              !draft.has_target() || draft.needs_workspace(model),
            ),
            on_click=send(if inspecting { Inspect } else { Preview }),
            [
              @html.text(
                if inspecting {
                  "Inspect repository"
                } else {
                  "Review setup"
                },
              ),
              @assets.decorative_icon(ChevronRight),
            ],
          ),
        )
      }
    }
  }
  fields.push(@html.div(class="actions", actions))
  @html.div(class="mc-today mc-setup-scroll", [
    @html.div(class="mc-setup mc-repository", fields),
  ])
}
