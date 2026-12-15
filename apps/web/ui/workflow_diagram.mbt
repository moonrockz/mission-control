// Shared pure SVG State Machine / BPMN workflow diagram panel, and the typed
// rows of its State Contract panel.

///|
/// Pure view-model descriptor for one workflow stage node in the SVG diagram.
pub(all) struct WorkflowDiagramNode {
  title : String
  subtitle : String
  count_in : Int32
  is_gate : Bool
  active : Bool
  accent : String
}

///|
/// The status of an entry of the State Contract panel. The panel shows each
/// status as text, never only as a color.
#derive(Eq, Debug)
pub(all) enum ContractRowStatus {
  Present
  Stale
  /// No artifact fact counts for the kind. `expected_producer` is the producer
  /// that the entry names, when a fact has the kind and a different producer.
  Missing(expected_producer~ : String?)
  NotTracked
}

///|
pub extend ContractRowStatus with Eq::{equal, not_equal}

///|
pub extend ContractRowStatus with @debug.Debug::{to_repr}

///|
/// The status of a row for the status of a kind in a reply.
pub fn ContractRowStatus::of_wire(
  status : @app.WireContractStatus,
) -> ContractRowStatus {
  match status {
    Present => Present
    Stale => Stale
    Missing(None) => Missing(expected_producer=None)
    Missing(Some(ProducerExpected(producer))) =>
      Missing(expected_producer=Some(producer))
    NotTracked => NotTracked
  }
}

///|
/// The text of the status: `Present`, `Missing`, `Stale` or `Not tracked`. A
/// `Missing` status with an expected producer names it, as in
/// `Missing: needs team:security`.
pub fn ContractRowStatus::text(self : ContractRowStatus) -> String {
  match self {
    Present => "Present"
    Stale => "Stale"
    Missing(expected_producer=None) => "Missing"
    Missing(expected_producer=Some(producer)) => "Missing: needs \{producer}"
    NotTracked => "Not tracked"
  }
}

///|
/// The style class of the text of the status.
fn ContractRowStatus::pill_class(self : ContractRowStatus) -> String {
  match self {
    Present => "mc-pill-good"
    Stale => "mc-pill-warn"
    Missing(..) => "mc-pill-bad"
    NotTracked => "mc-pill-muted"
  }
}

///|
/// One entry of the State Contract panel.
#derive(Eq, Debug)
pub(all) struct ContractRow {
  /// The label of the artifact kind.
  label : String
  /// The producer that the contract names for the kind.
  producer : String?
  /// The status of the kind for the selected item, or `None` for the contract
  /// of a stage without an item and for the demonstration data.
  status : ContractRowStatus?
  /// The workspace paths of the artifacts of the kind that are files.
  paths : ReadOnlyArray[String]
  /// The step that set the entry: the first step of the entry.
  set_by : @app.WireWorkflowStep?
  /// Each step of the entry that the merge refused.
  refused : ReadOnlyArray[@app.WireWorkflowStep]
}

///|
pub extend ContractRow with Eq::{equal, not_equal}

///|
pub extend ContractRow with @debug.Debug::{to_repr}

///|
/// A row with only a label, for the demonstration data and Workflow Studio.
pub fn ContractRow::of_text(label : String) -> ContractRow {
  { label, producer: None, status: None, paths: [], set_by: None, refused: [], }
}

///|
/// The row of an entry of a contract, with the status of its kind when the
/// reply has the contract of an item.
pub fn ContractRow::of_entry(
  entry : @app.WireContractEntry,
  status? : @app.WireStatusEntry,
) -> ContractRow {
  let paths : Array[String] = []
  if status is Some(found) {
    for artifact in found.artifacts {
      if artifact.path is Some(path) {
        paths.push(path)
      }
    }
  }
  let mut set_by : @app.WireWorkflowStep? = None
  for step in entry.steps {
    if step.result is Applied &&
      (step.change is Defined || step.change is EntryAdded) {
      set_by = Some(step)
    }
  }
  let set_by = match set_by {
    Some(_) => set_by
    None => entry.steps.get(0)
  }
  {
    label: entry.artifact_kind.label,
    producer: entry.producer,
    status: status.map(found => ContractRowStatus::of_wire(found.status)),
    paths: ReadOnlyArray::from_array(paths),
    set_by,
    refused: ReadOnlyArray::from_iter(
      entry.steps.iter().filter(step => step.result is Refused(_)),
    ),
  }
}

///|
/// The rows of one list of a contract, in the order of the entries. A waived
/// entry is not a required input and not an expected output, so it gives no
/// row. `statuses` is the list of the contract of the selected item, or `None`
/// for a stage that the user selected and that has no item.
pub fn contract_rows(
  entries : ReadOnlyArray[@app.WireContractEntry],
  statuses? : ReadOnlyArray[@app.WireStatusEntry],
) -> ReadOnlyArray[ContractRow] {
  let rows : Array[ContractRow] = []
  for entry in entries {
    guard !entry.waived else { continue }
    let status = statuses.bind(list => {
      list
      .iter()
      .find_first(found => found.artifact_kind.iri == entry.artifact_kind.iri)
    })
    rows.push(ContractRow::of_entry(entry, status?))
  }
  ReadOnlyArray::from_array(rows)
}

///|
/// What the State Contract panel shows.
#derive(Eq, Debug)
pub(all) enum ContractPanel {
  /// The required inputs and the expected outputs of a stage.
  StageContract(
    stage_title~ : String,
    inputs~ : ReadOnlyArray[ContractRow],
    outputs~ : ReadOnlyArray[ContractRow],
  )
  /// The effective workflow does not have the stage of the selected item, or
  /// the stage is off.
  StageNotInWorkflow(stage~ : String, workflow~ : String)
  /// A live workspace without a reply: the panel has no entry.
  NoContract
}

///|
pub extend ContractPanel with Eq::{equal, not_equal}

///|
pub extend ContractPanel with @debug.Debug::{to_repr}

///|
/// The name of a layer of the merge, as the panel shows it.
pub fn workflow_layer_label(layer : @app.WireWorkflowLayer) -> String {
  match layer {
    Preset => "Preset"
    PolicyRoot => "Policy root"
    Workspace => "Workspace"
  }
}

///|
/// The source of a step, as the panel shows it: the name of a built-in pack,
/// the path of a pack file, or the key and the file of a setting.
pub fn workflow_source_text(source : @app.WireWorkflowSource) -> String {
  match source {
    BuiltIn(name) => name.to_string()
    PackFile(path) => path
    Setting(file~, key~) => "\{key} in \{file}"
  }
}

///|
/// What a step tried to do, as the end of the sentence `... tried to`.
fn workflow_change_text(change : @app.WireWorkflowChange) -> String {
  match change {
    Defined => "define this item"
    EntryAdded => "add this entry"
    ProducerSet(producer) => "set the producer \{producer}"
    Waived => "waive this entry"
    ScoreFloorSet(floor) => "set the score floor \{floor.to_int()}"
    StageTurnedOn => "turn this stage on"
    StageTurnedOff => "turn this stage off"
    MarkSet(true) => "add the mark overridable"
    MarkSet(false) => "remove the mark overridable"
    StepAdded => "add this step"
    StepTurnedOn => "turn this step on"
    StepTurnedOff => "turn this step off"
    RoleAdded(role) => "add the role \{role}"
    RoleRemoved(role) => "remove the role \{role}"
    NestedWorkflowAdded(wf) => "nest the workflow \{wf}"
    NestedWorkflowRemoved(wf) => "remove the nested workflow \{wf}"
  }
}

///|
/// The sentence for a refused step: the layer, what it tried, the source and
/// the reason. Gives `None` for a step that the merge did not refuse.
pub fn workflow_refusal_text(step : @app.WireWorkflowStep) -> String? {
  guard step.result is Refused(reason) else { return None }
  let why = match reason {
    NotOverridable => "the item is not overridable"
    MarkNotPermitted => "this layer cannot change the mark overridable"
    InitialStage => "the initial stage of a workflow cannot be off"
  }
  Some(
    "\{workflow_layer_label(step.layer)} layer tried to \{workflow_change_text(step.change)} in \{workflow_source_text(step.source)}: \{why}.",
  )
}

///|
/// The accent color of the node of a stage.
pub fn workflow_stage_accent(stage : @app.WireStageId) -> String {
  match stage.to_string() {
    "explore" | "propose" => "var(--mc-cobalt)"
    "security" | "verify" => "var(--mc-wait)"
    "archived" => "var(--mc-good)"
    _ => "var(--mc-brand)"
  }
}

///|
/// The horizontal layout of the diagram: the distance between the centres of
/// two nodes, and the width of the drawing. A node is 108 units wide.
#derive(Eq, Debug)
pub struct WorkflowDiagramLayout {
  step_x : Int32
  width : Int32
}

///|
pub extend WorkflowDiagramLayout with Eq::{not_equal, equal}

///|
/// The width of the drawing for a workflow with six nodes or fewer.
let workflow_diagram_base_width : Int32 = 960

///|
/// The layout for `count` nodes. Through six nodes, the nodes share the base
/// width. With more nodes, each node keeps the distance 132 to the next node,
/// and the drawing gets wider, so two nodes never overlap.
pub fn WorkflowDiagramLayout::of_count(count : Int32) -> WorkflowDiagramLayout {
  if count <= 1 {
    { step_x: 200, width: workflow_diagram_base_width, }
  } else if count <= 6 {
    { step_x: 820 / count, width: workflow_diagram_base_width, }
  } else {
    let step_x = 132
    { step_x, width: 96 + (count - 1) * step_x + 96, }
  }
}

///|
/// The horizontal centre of the node at `index`.
pub fn WorkflowDiagramLayout::centre(
  self : WorkflowDiagramLayout,
  index : Int32,
) -> Int32 {
  96 + index * self.step_x
}

///|
/// `true` when the drawing is wider than the base width.
pub fn WorkflowDiagramLayout::is_wide(self : WorkflowDiagramLayout) -> Bool {
  self.width > workflow_diagram_base_width
}

///|
/// One selectable stage in Process, with its identity from the reply.
pub struct WorkflowStageNode {
  id : @app.WireStageId
  title : String
  count_in : Int32
  active : Bool
}

///|
/// The nodes of the diagram of an effective workflow: one node for each stage
/// that is on, in the order of the reply, with the label of the stage.
/// `count_in` gives the number of live intent items in a stage.
pub fn workflow_diagram_nodes(
  workflow : @app.WireEffectiveWorkflow,
  count_in~ : (@app.WireStageId) -> Int32,
  active? : @app.WireStageId,
) -> ReadOnlyArray[WorkflowStageNode] {
  let nodes : Array[WorkflowStageNode] = []
  for stage in workflow.stages {
    guard stage.enabled else { continue }
    let count = count_in(stage.id)
    nodes.push({
      id: stage.id,
      title: stage.label,
      count_in: count,
      active: active == Some(stage.id),
    })
  }
  ReadOnlyArray::from_array(nodes)
}

///|
/// One row of a list of the State Contract panel: the label with the producer
/// and the status, then the paths, the layer and the source, and one line for
/// each refused step.
fn contract_row_view(row : ContractRow, icon? : @assets.Icon) -> @html.Html {
  let head : Array[@html.Html] = []
  if icon is Some(glyph) {
    head.push(@assets.decorative_icon(glyph, size=Lg))
  }
  head.push(@html.span(style=["font-weight:550"], row.label))
  if row.producer is Some(producer) {
    head.push(
      @html.span(
        class="mc-chip-tag",
        attrs=@html.Attrs::build().title("Producer"),
        producer,
      ),
    )
  }
  if row.status is Some(status) {
    head.push(@html.span(class=status.pill_class(), status.text()))
  }
  let lines : Array[@html.Html] = [
    @html.div(
      style=["display:flex;flex-wrap:wrap;align-items:center;gap:0.375rem"],
      head,
    ),
  ]
  for path in row.paths {
    lines.push(
      @html.div(
        style=[
          "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
        ],
        path,
      ),
    )
  }
  if row.set_by is Some(step) {
    lines.push(
      @html.div(
        style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
        "\{workflow_layer_label(step.layer)} · \{workflow_source_text(step.source)}",
      ),
    )
  }
  for step in row.refused {
    if workflow_refusal_text(step) is Some(text) {
      lines.push(
        @html.div(style=["font-size:0.6875rem;color:var(--mc-wait-fg)"], text),
      )
    }
  }
  @html.li(
    style=[
      "display:flex;flex-direction:column;gap:0.1875rem;font-size:0.8125rem;padding:0.25rem 0",
    ],
    lines,
  )
}

///|
/// The identifier of the heading of the list `Required Inputs` of the State
/// Contract panel. A page shows one panel, so the identifier is unique.
pub let contract_inputs_heading_id : String = "mc-contract-inputs-title"

///|
/// The identifier of the heading of the list `Expected Outputs` of the State
/// Contract panel.
pub let contract_outputs_heading_id : String = "mc-contract-outputs-title"

///|
/// One list of the State Contract panel. Its heading is a heading element
/// with `heading_id`, and it names the list for assistive technology. A list
/// without a row states that the stage requires, or produces, no artifact.
fn contract_list_card(
  heading : String,
  rows : ReadOnlyArray[ContractRow],
  heading_id~ : String,
  empty_text~ : String,
) -> @html.Html {
  @html.div(
    class="mc-surface-card",
    style=[
      "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.375rem",
    ],
    [
      @html.h3(id=heading_id, class="mc-kicker", style=["margin:0"], heading),
      if rows.is_empty() {
        @html.div(
          style=["font-size:0.8125rem;color:var(--rui-muted-foreground)"],
          empty_text,
        )
      } else {
        @html.ul(
          attrs=@html.Attrs::build().aria_labelledby(heading_id),
          style=[
            "list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:0.25rem",
          ],
          rows.iter().map(row => contract_row_view(row)).to_array(),
        )
      },
    ],
  )
}

///|
/// A card of the State Contract panel that has one sentence and no entry.
fn contract_notice_card(text : String) -> @html.Html {
  @html.div(
    class="mc-surface-card",
    style=[
      "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.375rem",
    ],
    [
      @html.span(class="mc-kicker", "State Contract"),
      @html.div(style=["font-size:0.8125rem"], text),
    ],
  )
}

///|
/// The State Contract panel: the required inputs and the expected outputs of a
/// stage, or one sentence when the panel has no contract to show.
pub fn contract_panel_view(panel : ContractPanel) -> @html.Html {
  match panel {
    StageContract(stage_title~, inputs~, outputs~) =>
      @html.div(
        style=[
          "display:grid;grid-template-columns:repeat(auto-fit,minmax(16rem,1fr));gap:0.75rem",
        ],
        [
          contract_list_card(
            "State Contract: \{stage_title} — Required Inputs",
            inputs,
            heading_id=contract_inputs_heading_id,
            empty_text="This stage requires no artifact.",
          ),
          contract_list_card(
            "State Contract: \{stage_title} — Expected Outputs",
            outputs,
            heading_id=contract_outputs_heading_id,
            empty_text="This stage produces no artifact.",
          ),
        ],
      )
    StageNotInWorkflow(stage~, workflow~) =>
      contract_notice_card(
        "The workflow \{workflow} has no stage \{stage}, so this item has no contract in it.",
      )
    NoContract =>
      contract_notice_card(
        "The workflow of this workspace is not loaded, so there is no contract to show.",
      )
  }
}

///|
/// The problems of the effective workflow: their number, and each problem
/// with its message and its source. Shows nothing for a workflow without a
/// problem.
pub fn workflow_problems_view(
  problems : ReadOnlyArray[@app.WireWorkflowProblem],
) -> @html.Html {
  guard !problems.is_empty() else { return @html.nothing }
  let count = problems.length()
  @html.div(
    class="mc-surface-card",
    attrs=@html.Attrs::build().role("status"),
    style=[
      "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem;border-color:var(--mc-wait)",
    ],
    [
      @html.span(
        class="mc-kicker",
        if count == 1 {
          "Workflow problems: 1 problem"
        } else {
          "Workflow problems: \{count} problems"
        },
      ),
      @html.ul(
        style=[
          "list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:0.5rem",
        ],
        problems
        .iter()
        .map(problem => {
          @html.li(
            style=[
              "display:flex;flex-direction:column;gap:0.1875rem;font-size:0.8125rem",
            ],
            [
              @html.div(problem.message),
              match problem.source {
                Some(source) =>
                  @html.div(
                    style=[
                      "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
                    ],
                    "Source: \{workflow_source_text(source)}",
                  )
                None => @html.nothing
              },
            ],
          )
        })
        .to_array(),
      ),
    ],
  )
}

///|
/// Renders the interactive SVG State Machine / BPMN workflow preview card, the
/// problems of the workflow and the State Contract panel of the active stage.
pub fn workflow_diagram_panel(
  project_name~ : String,
  preset_id~ : String,
  floor_val~ : Int32,
  is_bpmn~ : Bool,
  active_label~ : String,
  nodes~ : ReadOnlyArray[WorkflowDiagramNode],
  stage_buttons~ : Array[@html.Html],
  contract~ : ContractPanel,
  problems~ : ReadOnlyArray[@app.WireWorkflowProblem] = [],
) -> @html.Html {
  let count = nodes.length()
  let layout = WorkflowDiagramLayout::of_count(count)
  let svg_children : Array[@svg.Svg] = []
  if is_bpmn {
    for
      node in @assets.workflow_svg_lane(
        "LANE: \{project_name} · \{preset_id}",
        width=layout.width - 24,
      ) {
      svg_children.push(node)
    }
  }
  svg_children.push(@assets.workflow_svg_start(is_bpmn~))
  for idx = 0; idx < count; idx = idx + 1 {
    let stage = nodes[idx]
    let cx = layout.centre(idx)
    let stroke = if stage.active { "var(--mc-brand)" } else { stage.accent }
    let fill = if stage.active {
      "var(--mc-brand-surface)"
    } else {
      "var(--rui-background)"
    }
    if idx == 0 {
      svg_children.push(@assets.workflow_svg_connector(x1=37, x2=cx - 56))
    }
    if idx < count - 1 {
      let next_cx = layout.centre(idx + 1)
      let start_x = cx + (if is_bpmn && stage.is_gate { 40 } else { 54 })
      let end_x = next_cx -
        (if is_bpmn && nodes[idx + 1].is_gate { 42 } else { 56 })
      svg_children.push(@assets.workflow_svg_connector(x1=start_x, x2=end_x))
    }
    if stage.is_gate && idx > 0 {
      let prev_cx = layout.centre(idx - 1)
      for
        node in @assets.workflow_svg_gate_loop(
          cx~,
          prev_cx~,
          label="gate_failed (Score < \{floor_val})",
        ) {
        svg_children.push(node)
      }
    }
    if is_bpmn && stage.is_gate {
      for
        node in @assets.workflow_svg_bpmn_gate(
          cx~,
          label="\{stage.title} (\{stage.count_in})",
          fill~,
          stroke~,
          active=stage.active,
        ) {
        svg_children.push(node)
      }
    } else {
      for
        node in @assets.workflow_svg_stage(
          cx~,
          title=stage.title,
          subtitle=stage.subtitle,
          is_bpmn~,
          fill~,
          stroke~,
          active=stage.active,
        ) {
        svg_children.push(node)
      }
    }
  }
  @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
    @html.div(class="mc-surface-card", [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;padding:0.625rem 0.875rem;border-bottom:1px solid var(--rui-border);font-size:0.75rem;flex-wrap:wrap;gap:0.5rem",
        ],
        [
          @html.div(style=["display:flex;align-items:center;gap:0.5rem"], [
            @html.strong("moonrockz/diagrams.mbt preview"),
            @html.span(
              style=["color:var(--rui-muted-foreground)"],
              if is_bpmn {
                "moonrockz/bpmn + diagrams-svg"
              } else {
                "diagrams-mermaid + diagrams-svg"
              },
            ),
          ]),
          @html.span(
            style=["color:var(--mc-brand-fg);font-weight:600"],
            active_label,
          ),
        ],
      ),
      if layout.is_wide() {
        // A drawing that is wider than the card scrolls, so its nodes keep
        // their size. The region takes the focus, so the keys can scroll it.
        @html.div(
          style=["overflow-x:auto"],
          attrs=@html.Attrs::build()
            .role("group")
            .aria_label("Workflow diagram")
            .tabindex(0),
          [
            @svg.svg(
              view_box="0 0 \{layout.width} 236",
              style=[
                "width:100%;min-width:\{layout.width}px;height:15rem;display:block",
              ],
              svg_children,
            ),
          ],
        )
      } else {
        @svg.svg(
          view_box="0 0 \{layout.width} 236",
          style=["width:100%;height:15rem;display:block"],
          svg_children,
        )
      },
      @html.div(
        style=[
          "display:flex;flex-wrap:wrap;gap:0.375rem;padding:0.625rem 0.875rem;border-top:1px solid var(--rui-border)",
        ],
        stage_buttons,
      ),
    ]),
    workflow_problems_view(problems),
    contract_panel_view(contract),
  ])
}

///|
/// The selected stage has one heading and two named artifact lists.
/// Status, paths and refused settings stay with the affected artifact.
pub fn stage_details(
  panel : ContractPanel,
  close : @cmd.Cmd,
  destinations~ : Array[String] = [],
) -> @html.Html {
  guard panel is StageContract(stage_title~, inputs~, outputs~) else {
    return contract_panel_view(panel)
  }
  let entries = [..inputs, ..outputs]
  let common_source = match entries.get(0) {
    Some({ set_by: Some(step), .. }) if entries.length() > 1 &&
      entries
      .iter()
      .all(row => {
        row.set_by is Some(other) &&
        other.layer == step.layer &&
        other.source == step.source
      }) => Some(step)
    _ => None
  }
  let column = (id : String, label : String, rows : ReadOnlyArray[ContractRow]) => {
    let input = id == contract_inputs_heading_id
    @html.div([
      @html.h4(
        id~,
        attrs=@html.Attrs::build().aria_label(
          if input {
            "Required Inputs"
          } else {
            "Expected Outputs"
          },
        ),
        label,
      ),
      if rows.is_empty() {
        @html.span(if input { "None required" } else { "None expected" })
      } else {
        @html.ul(
          attrs=@html.Attrs::build().aria_labelledby(id),
          rows
          .iter()
          .map(row => {
            let icon : @assets.Icon = match row.label {
              "Check result" => Activity
              "Review verdict" => BookOpen
              "Pull request" => Branch
              _ => FileText
            }
            contract_row_view(
              if common_source is Some(_) {
                { ..row, set_by: None, }
              } else {
                row
              },
              icon~,
            )
          })
          .to_array(),
        )
      },
    ])
  }
  @html.section(
    class="mc-flow-contract",
    attrs=@html.Attrs::build().aria_label("Stage details").aria_live("polite"),
    [
      @html.div(class="mc-flow-contract-head", [
        @html.h3(stage_title),
        @rui.button(
          variant=Ghost,
          size=IconSm,
          attrs=@html.Attrs::build().aria_label("Close stage details"),
          on_click=close,
          @assets.decorative_icon(Close),
        ),
      ]),
      @html.div(class="mc-flow-artifacts", [
        column(contract_inputs_heading_id, "Inputs", inputs),
        column(contract_outputs_heading_id, "Outputs", outputs),
      ]),
      if !destinations.is_empty() {
        @html.div(
          class="mc-flow-source",
          "Next stages · " + destinations.join(" · "),
        )
      } else {
        @html.nothing
      },
      match common_source {
        Some(step) =>
          @html.div(
            class="mc-flow-source",
            "\{workflow_layer_label(step.layer)} · \{workflow_source_text(step.source)}",
          )
        None => @html.nothing
      },
    ],
  )
}
