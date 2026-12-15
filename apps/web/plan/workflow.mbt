///|
/// The stage of the effective workflow with this identifier text, when the
/// workflow has the stage and the stage is on.
fn live_stage_on(
  workflow : @app.WireEffectiveWorkflow,
  stage : String,
) -> @app.WireWorkflowStage? {
  let id = @app.WireStageId::WireStageId(stage) catch { _ => return None }
  match workflow.stage(id) {
    Some(found) if found.enabled => Some(found)
    _ => None
  }
}

///|
/// The stage that the `State Machine` and `BPMN 2.0` views show as active for
/// a live workspace: the stage that the user selected with a stage control, or
/// the stage of the selected live intent item. Gives `None` when the effective
/// workflow does not have that stage, or the stage is off.
pub fn live_active_stage(
  sdlc : @app.WorkspaceSdlc,
  active_item : @app.WireIntentItem?,
  chosen_stage : @app.WireStageId?,
) -> @app.WireWorkflowStage? {
  let workflow = sdlc.effective_workflow
  if chosen_stage is Some(stage) &&
    live_stage_on(workflow, stage.to_string()) is Some(found) {
    return Some(found)
  }
  active_item.bind(item => live_stage_on(workflow, item.stage))
}

///|
/// What the State Contract panel shows for a live workspace (UI-1).
///
/// - Without a reply of `evaluate_workspace_sdlc`, the panel has no entry.
/// - A stage that the user selected with a stage control gives the contract of
///   that stage with status only for the matching work item.
/// - The selected live intent item gives the contract of its stage with the
///   status of each kind, or the fact that the workflow does not have the
///   stage of the item.
pub fn live_contract_panel(
  sdlc : @app.WorkspaceSdlc?,
  active_item : @app.WireIntentItem?,
  chosen_stage : @app.WireStageId?,
) -> @ui.ContractPanel {
  guard sdlc is Some(reply) else { return NoContract }
  let workflow = reply.effective_workflow
  guard live_active_stage(reply, active_item, chosen_stage) is Some(stage) else {
    return match active_item {
      Some(item) =>
        StageNotInWorkflow(stage=item.stage, workflow=workflow.name.to_string())
      None => NoContract
    }
  }
  if active_item is Some(item) &&
    item.stage == stage.id.to_string() &&
    @state.live_eval_for(sdlc, item.id) is Some(evaluation) &&
    evaluation.stage == item.stage {
    match evaluation.contract {
      Evaluated(requires~, produces~) =>
        return StageContract(
          stage_title=stage.label,
          inputs=@ui.contract_rows(stage.requires, statuses=requires),
          outputs=@ui.contract_rows(stage.produces, statuses=produces),
        )
      StageNotInWorkflow =>
        return StageNotInWorkflow(
          stage=item.stage,
          workflow=workflow.name.to_string(),
        )
    }
  }
  StageContract(
    stage_title=stage.label,
    inputs=@ui.contract_rows(stage.requires),
    outputs=@ui.contract_rows(stage.produces),
  )
}

///|
fn diagram_switch(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let button = (diagram : @state.WorkflowDiagram, label : String) => {
    let active = model.workflow_diagram == diagram
    @html.button(
      class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
      type_="button",
      attrs=@html.Attrs::build().aria_pressed(active.to_string()),
      on_click=emit(WorkflowDiagramChosen(diagram)),
      label,
    )
  }
  @html.div(
    class="mc-seg",
    attrs=@html.Attrs::build().role("group").aria_label("Diagram"),
    [button(StateMachine, "State Machine"), button(Bpmn, "BPMN 2.0")],
  )
}

///|
fn diagram_zoom(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let zoom = model.workflow_zoom.value()
  let control = (label : String, value : Int32, content : @html.Html) => {
    @html.button(
      type_="button",
      title=label,
      attrs=@html.Attrs::build()
        .aria_label(label)
        .disabled(value < 75 || value > 175),
      on_click=emit(WorkflowZoomChanged(@diagrams.ZoomPercent::clamped(value))),
      content,
    )
  }
  @html.div(class="mc-workflow-zoom", [
    control("Zoom out", zoom - 25, @html.text("−")),
    control("Reset zoom", 100, @html.text("\{zoom}%")),
    control("Zoom in", zoom + 25, @assets.decorative_icon(Plus, size=Lg)),
    control("Fit diagram", 100, @assets.decorative_icon(Maximize, size=Lg)),
  ])
}

///|
fn stage_icon(id : @app.WireStageId) -> @assets.Icon {
  match id.to_string() {
    "explore" => Search
    "propose" => FileText
    "proposal-review" | "review" | "verify" => BookOpen
    "security" => Shield
    "implement" => Wrench
    "publish" | "release" => ArrowUp
    _ => Activity
  }
}

///|
fn stage_button(
  nodes : ReadOnlyArray[@ui.WorkflowStageNode],
  index : Int32,
  terminal~ : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let node = nodes[index]
  let name = if node.count_in > 0 {
    "\{node.title} (\{node.count_in})"
  } else {
    node.title
  }
  @html.button(
    id=@state.stage_trigger_id(node.id),
    class=if terminal { "mc-flow-stage terminal" } else { "mc-flow-stage" },
    type_="button",
    attrs=@html.Attrs::build()
      .aria_label(name)
      .title(node.title)
      .aria_pressed(node.active.to_string())
      .on_keydown(event => {
        guard !event.is_composing() &&
          !event.alt_key() &&
          !event.ctrl_key() &&
          !event.meta_key() &&
          !event.shift_key() else {
          @cmd.none
        }
        let count = nodes.length()
        let next = match event.key() {
          "ArrowDown" | "ArrowRight" => (index + 1) % count
          "ArrowUp" | "ArrowLeft" => (index + count - 1) % count
          "Home" => 0
          "End" => count - 1
          _ => return @cmd.none
        }
        event.prevent_default()
        emit(FocusWorkflowStage(nodes[next].id))
      }),
    on_click=emit(PlanStageChosen(node.id)),
    [
      if terminal {
        @html.span(
          class="mc-flow-end",
          attrs=@html.Attrs::build().aria_hidden("true"),
          @html.nothing,
        )
      } else {
        @assets.decorative_icon(stage_icon(node.id), size=Xl)
      },
      @html.span(class="mc-flow-label", node.title),
      if node.count_in > 0 {
        @html.span(class="mc-flow-count", node.count_in.to_string())
      } else {
        @html.nothing
      },
    ],
  )
}

///|
/// The effective workflow for the open workspace. Never substitute a preset
/// or a demonstration when the live reply is absent.
pub fn workflow_view(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  guard model.active_workspace_value() is Some({ folder: Present, .. }) else {
    return @ui.status_notice_card(
      "No workflow selected", "Choose an available workspace.",
    )
  }
  guard model.active_sdlc_load() is Ready(sdlc) else {
    return match model.active_sdlc_load() {
      Failed(message) =>
        @ui.status_notice_card("Could not load workflow", message)
      _ =>
        @html.div(
          attrs=@html.Attrs::build().role("status"),
          "Loading workflow…",
        )
    }
  }
  let workflow = sdlc.effective_workflow
  let intent = model.active_live_intent()
  let item = intent.bind(i => model.selected_live_intent_item(i))
  let active = model.inspected_stage()
  let counts : Map[String, Int32] = Map([])
  if intent is Some(data) {
    for change in data.items {
      counts[change.stage] = counts.get(change.stage).unwrap_or(0) + 1
    }
  }
  let nodes = @ui.workflow_diagram_nodes(
    workflow,
    count_in=id => counts.get(id.to_string()).unwrap_or(0),
    active?,
  )
  // Only connect adjacent stages if the workflow actually permits the move.
  // For a branch or a loop, name the destinations in the stage details.
  let successors : Map[String, Array[@app.WireStageId]] = Map([])
  for edge in workflow.transitions {
    successors.get_or_init(edge.from.to_string(), () => []).push(edge.to)
  }
  // The reply preserves declaration order and omits the initial stage.
  // Reachability only proves a start when a single node has no incoming
  // transition. Never point at an arbitrary stage in a cycle or branch.
  let incoming : Map[String, Bool] = Map([])
  for edge in workflow.transitions {
    incoming[edge.to.to_string()] = true
  }
  let roots = nodes.filter(node => !incoming.contains(node.id.to_string()))
  let show_start = roots.length() == 1 && roots[0].id == nodes[0].id
  let track = []
  if show_start {
    track.push(@html.span(class="mc-flow-start", @html.nothing))
  }
  let destinations = []
  let mut adjacent = true
  for index, node in nodes {
    let edge = if adjacent { "mc-flow-edge" } else { "mc-flow-edge gap" }
    if index != 0 || show_start {
      track.push(@html.span(class=edge, @html.nothing))
    }
    let next = successors.get(node.id.to_string()).unwrap_or([])
    track.push(stage_button(nodes, index, terminal=next.is_empty(), emit))
    adjacent = nodes.get(index + 1) is Some(after) && next.contains(after.id)
    if node.active && (!adjacent || next.length() > 1) {
      for target in nodes {
        if next.contains(target.id) {
          destinations.push(target.title)
        }
      }
    }
  }
  let panel = if model.stage_inspection is Dismissed ||
    (active is None && item is None) {
    @html.nothing
  } else {
    @ui.stage_details(
      live_contract_panel(Some(sdlc), item, active),
      emit(StageDismissed),
      destinations~,
    )
  }
  let zoom = model.workflow_zoom.value()
  @html.div(class="mc-workflow-frame", [
    @html.div(class="mc-workflow-bar", [
      @html.h2(workflow.title),
      diagram_switch(model, emit),
    ]),
    @ui.workflow_problems_view(workflow.problems),
    match model.active_intent_load() {
      Failed(message) =>
        @ui.status_notice_card("Could not load changes", message)
      Loading | Idle =>
        @html.div(
          attrs=@html.Attrs::build().role("status"),
          "Loading changes…",
        )
      Ready(_) if model.selected_live_intent is Some(_) && item is None =>
        @ui.status_notice_card(
          "Selected change unavailable", "Choose a change in Plan.",
        )
      Ready(_) => @html.nothing
    },
    if nodes.is_empty() {
      @ui.status_notice_card(
        "No enabled stages", "Check the workflow settings for this workspace.",
      )
    } else {
      @html.div(
        class=if zoom > 100 {
          "mc-workflow-canvas enlarged"
        } else {
          "mc-workflow-canvas"
        },
        [
          @html.div(class="mc-flow-viewport", [
            @html.div(class="mc-flow-space", style=["zoom:\{zoom}%"], [
              @html.div(
                class=if model.workflow_diagram is Bpmn {
                  "mc-flow-track bpmn"
                } else {
                  "mc-flow-track"
                },
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("\{workflow.title} stages"),
                track,
              ),
            ]),
          ]),
          diagram_zoom(model, emit),
        ],
      )
    },
    panel,
  ])
}
