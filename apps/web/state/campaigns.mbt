// Isolated pure TEA state & reducer for `Delivery > Campaigns` (Phase 1a + 1b).
// Zero `extern "js"`, zero DOM, zero transport — all I/O flows via `Effect::CampaignsCall`.

///|
/// Sub-tabs inside `Delivery > Campaigns` (Orient -> Act -> Track -> History -> Health).
#derive(Eq, Debug)
pub(all) enum CampaignsSubTab {
  OverviewSubTab
  RegisterSubTab
  CommitmentsSubTab
  JournalSubTab
  HealthSubTab
}

///|
pub extend CampaignsSubTab with Eq::{equal, not_equal}

///|
pub extend CampaignsSubTab with @debug.Debug::{to_repr}

///|
pub fn CampaignsSubTab::all() -> ReadOnlyArray[CampaignsSubTab] {
  [
    OverviewSubTab,
    RegisterSubTab,
    CommitmentsSubTab,
    JournalSubTab,
    HealthSubTab,
  ]
}

///|
pub fn CampaignsSubTab::label(self : CampaignsSubTab) -> String {
  match self {
    OverviewSubTab => "Overview"
    RegisterSubTab => "Register"
    CommitmentsSubTab => "Commitments"
    JournalSubTab => "Journal"
    HealthSubTab => "Health"
  }
}

///|
pub fn CampaignsSubTab::id(self : CampaignsSubTab) -> String {
  match self {
    OverviewSubTab => "mc-campaigns-tab-overview"
    RegisterSubTab => "mc-campaigns-tab-register"
    CommitmentsSubTab => "mc-campaigns-tab-commitments"
    JournalSubTab => "mc-campaigns-tab-journal"
    HealthSubTab => "mc-campaigns-tab-health"
  }
}

///|
/// Standard ARIA arrow-key roving across campaign sub-tabs.
pub fn CampaignsSubTab::move_tab(
  self : CampaignsSubTab,
  key : String,
) -> CampaignsSubTab? {
  let tabs = CampaignsSubTab::all()
  guard tabs.search(self) is Some(idx) else { return None }
  let n = tabs.length()
  match key {
    "ArrowRight" => Some(tabs[(idx + 1) % n])
    "ArrowLeft" => Some(tabs[(idx + n - 1) % n])
    "Home" => Some(tabs[0])
    "End" => Some(tabs[n - 1])
    _ => None
  }
}

///|
/// Saved register views (default: `NeedsDecisionFilter`).
#derive(Eq, Debug)
pub(all) enum CampaignsFilter {
  NeedsDecisionFilter
  ResurfacedFilter
  AllActiveFilter
  RedactedFilter
  AcceptedRiskFilter
  DeferredFilter
  SupersededFilter
}

///|
pub extend CampaignsFilter with Eq::{equal, not_equal}

///|
pub extend CampaignsFilter with @debug.Debug::{to_repr}

///|
pub fn CampaignsFilter::all() -> ReadOnlyArray[CampaignsFilter] {
  [
    NeedsDecisionFilter,
    ResurfacedFilter,
    AllActiveFilter,
    RedactedFilter,
    AcceptedRiskFilter,
    DeferredFilter,
    SupersededFilter,
  ]
}

///|
pub fn CampaignsFilter::label(self : CampaignsFilter) -> String {
  match self {
    NeedsDecisionFilter => "Needs decision"
    ResurfacedFilter => "Resurfaced"
    AllActiveFilter => "All active"
    RedactedFilter => "Redacted"
    AcceptedRiskFilter => "Accepted risk"
    DeferredFilter => "Deferred"
    SupersededFilter => "Superseded"
  }
}

///|
/// Grouping mode over real `hunt:` fields (`group`, `repo`, explicit D15 `root_cause_id`).
#derive(Eq, Debug)
pub(all) enum CampaignsGroupBy {
  GroupNone
  GroupByGroup
  GroupByRepo
  GroupByRootCause
}

///|
pub extend CampaignsGroupBy with Eq::{equal, not_equal}

///|
pub extend CampaignsGroupBy with @debug.Debug::{to_repr}

///|
/// Outbound HTTP calls handled exclusively by `apps/web/connection/campaigns.mbt`.
#derive(Eq, Debug)
pub(all) enum CampaignsRequest {
  FetchCampaigns
  FetchCampaignDetail(String)
  PreviewCampaignSession(String, @camp.StagePreviewRequest)
  CommitCampaignSession(String, @camp.CommitSessionRequest)
  LookupExplainDiff(String, String)
  GenerateExplainDiff(String, String, @camp.ExplainDiffRequest)
  RefreshPrStatuses(String, @camp.PrStatusRefreshRequest)
  UpdateCursor(String, @camp.CursorUpdateRequest)
  LaunchFixRun(String, String, @camp.FixRunLaunchRequest)
}

///|
pub extend CampaignsRequest with Eq::{equal, not_equal}

///|
pub extend CampaignsRequest with @debug.Debug::{to_repr}

///|
/// Undo entry storing a batch of `(item_id, previous_staged_decision)` changes
/// so both single and manual bulk triage undo atomically in one `z` press.
#derive(Eq, Debug)
pub(all) struct UndoEntry {
  changes : Array[(String, @camp.StagedDecision?)]
}

///|
pub extend UndoEntry with Eq::{equal, not_equal}

///|
pub extend UndoEntry with @debug.Debug::{to_repr}

///|
/// Draft form fields for the currently inspected item or modal triage card.
#derive(Eq, Debug)
pub(all) struct TriageDraft {
  pending_action : String
  owner : String
  jira_key : String
  duplicate_of : String
  reason : String
  expires_on : String
  validation_error : String
  verify_evidence : String
  verify_by : String
  verify_deploy_sha : String
  verify_note : String
}

///|
pub extend TriageDraft with Eq::{equal, not_equal}

///|
pub extend TriageDraft with @debug.Debug::{to_repr}

///|
pub fn TriageDraft::empty() -> TriageDraft {
  {
    pending_action: "",
    owner: "",
    jira_key: "",
    duplicate_of: "",
    reason: "",
    expires_on: "",
    validation_error: "",
    verify_evidence: "",
    verify_by: "",
    verify_deploy_sha: "",
    verify_note: "",
  }
}

///|
pub fn TriageDraft::of_item(
  item : @camp.CampaignItem,
  staged : @camp.StagedDecision?,
) -> TriageDraft {
  let t = match staged {
    Some(s) => s.triage
    None => item.triage
  }
  let (ve, vb, vd, vn) = match t.verification {
    Some(v) => (v.validation_evidence, v.verified_by, v.deploy_sha, v.note)
    None => ("", t.owner, "", "")
  }
  {
    pending_action: t.status,
    owner: t.owner,
    jira_key: t.jira_key,
    duplicate_of: t.duplicate_of,
    reason: t.reason,
    expires_on: t.expires_on,
    validation_error: "",
    verify_evidence: ve,
    verify_by: vb,
    verify_deploy_sha: vd,
    verify_note: vn,
  }
}

///|
/// Active per-item `/explain-diff-html` state (holds only the currently
/// inspected item's report to keep TEA model equality cheap).
#derive(Eq, Debug)
pub(all) struct ExplainDiffState {
  item_id : String
  loading : Bool
  mode : String
  viewer_open : Bool
  show_source : Bool
  error : String
  report : @camp.ExplainDiffReport?
}

///|
pub extend ExplainDiffState with Eq::{equal, not_equal}

///|
pub extend ExplainDiffState with @debug.Debug::{to_repr}

///|
pub fn ExplainDiffState::empty() -> ExplainDiffState {
  {
    item_id: "",
    loading: false,
    mode: "deterministic",
    viewer_open: false,
    show_source: false,
    error: "",
    report: None,
  }
}

///|
/// Full isolated state for `Delivery > Campaigns`.
#derive(Eq, Debug)
pub(all) struct CampaignsState {
  flag_enabled : Bool
  active_tab : Bool
  sub_tab : CampaignsSubTab
  loading : Bool
  error : String
  summaries : Array[@camp.CampaignSummary]
  selected_campaign_id : String
  detail : @camp.CampaignDetail?
  filter : CampaignsFilter
  search_query : String
  group_by : CampaignsGroupBy
  selected_item_id : String?
  modal_open : Bool
  inbox_index : Int32
  draft : TriageDraft
  staged : Array[@camp.StagedDecision]
  undo_stack : Array[UndoEntry]
  preview : @camp.StagePreviewResponse?
  preview_loading : Bool
  committing : Bool
  last_commit : @camp.CommitSessionResult?
  explain : ExplainDiffState
  pr_refreshing : Bool
  pr_last_observed_at : String
  pr_status_notice : String
  selected_bulk_ids : Array[String]
  bulk_confirm_action : String
  bulk_error : String
  journal_kind_filter : String
  journal_search : String
  cursor_saving : Bool
  fix_run_confirm_item : String
  fix_run_launching : Bool
  fix_run_notice : String
  cluster_collapse_rc : String
  cluster_collapse_target : String
}

///|
pub extend CampaignsState with Eq::{equal, not_equal}

///|
pub extend CampaignsState with @debug.Debug::{to_repr}

///|
pub fn CampaignsState::initial() -> CampaignsState {
  {
    flag_enabled: true,
    active_tab: false,
    sub_tab: RegisterSubTab,
    loading: false,
    error: "",
    summaries: [],
    selected_campaign_id: "",
    detail: None,
    filter: NeedsDecisionFilter,
    search_query: "",
    group_by: GroupNone,
    selected_item_id: None,
    modal_open: false,
    inbox_index: 0,
    draft: TriageDraft::empty(),
    staged: [],
    undo_stack: [],
    preview: None,
    preview_loading: false,
    committing: false,
    last_commit: None,
    explain: ExplainDiffState::empty(),
    pr_refreshing: false,
    pr_last_observed_at: "",
    pr_status_notice: "",
    selected_bulk_ids: [],
    bulk_confirm_action: "",
    bulk_error: "",
    journal_kind_filter: "all",
    journal_search: "",
    cursor_saving: false,
    fix_run_confirm_item: "",
    fix_run_launching: false,
    fix_run_notice: "",
    cluster_collapse_rc: "",
    cluster_collapse_target: "",
  }
}

///|
/// Messages handled purely by `step_campaigns`.
#derive(Eq, Debug)
pub(all) enum CampaignsMsg {
  LoadList
  ListLoaded(Array[@camp.CampaignSummary])
  ListFailed(String)
  SelectCampaign(String)
  DetailLoaded(@camp.CampaignDetail)
  DetailFailed(String)
  SubTabChosen(CampaignsSubTab)
  FilterChosen(CampaignsFilter)
  SearchTyped(String)
  GroupByChosen(CampaignsGroupBy)
  SelectItem(String?)
  OpenInboxModal
  CloseInboxModal
  InboxNext
  InboxPrev
  InboxChooseAction(String)
  DraftOwnerTyped(String)
  DraftJiraKeyTyped(String)
  DraftDuplicateOfTyped(String)
  DraftReasonTyped(String)
  DraftExpiresOnTyped(String)
  StageDecision(String, String)
  ExtendCommitment(String)
  UndoLastDecision
  ClearStaged
  PreviewLoaded(@camp.StagePreviewResponse)
  PreviewFailed(String)
  CommitRequested
  CommitReplied(@camp.CommitSessionResult)
  CommitFailed(String)
  CopyCommitmentText(String, String)
  ExplainDiffLookupLoaded(String, @camp.ExplainDiffReport)
  ExplainDiffLookupFailed(String, String)
  ExplainDiffRequested(String, String, Bool)
  ExplainDiffLoaded(String, @camp.ExplainDiffReport)
  ExplainDiffFailed(String, String)
  OpenExplainViewer
  CloseExplainViewer
  ToggleExplainSource
  ExplainModeChosen(String)
  CopyExplainText(String, String)
  OpenContextLink(@camp.ResolvedCampaignLink)
  JumpToRegisterFilter(CampaignsFilter)
  JumpToRegisterBucket(CampaignsGroupBy, String)
  JumpToCommitments
  JumpToOverviewSection(String)
  RefreshPrStatusesRequested(Bool)
  PrStatusesLoaded(@camp.PrStatusRefreshResponse)
  PrStatusesFailed(String)
  ToggleBulkSelect(String)
  ToggleBulkSelectAllVisible
  ClearBulkSelection
  BulkActionRequested(String)
  BulkActionConfirmed(String)
  BulkActionCancelled
  JournalFilterChosen(String)
  JournalSearchTyped(String)
  MarkCursorCaughtUp
  ToggleCursorCompareMode
  CursorUpdated(@camp.CursorUpdateResponse)
  CursorUpdateFailed(String)
  RequestFixRunConfirm(String)
  CancelFixRunConfirm
  ConfirmFixRunLaunch(String)
  FixRunLaunchReplied(String, @camp.FixRunLaunchResult)
  FixRunLaunchFailed(String, String)
  JumpToItemInRegister(String)
  DraftVerifyEvidenceTyped(String)
  DraftVerifyByTyped(String)
  DraftVerifyDeployShaTyped(String)
  DraftVerifyNoteTyped(String)
  StageVerification(String)
  OpenClusterCollapse(String, String)
  ClusterCollapseTargetChosen(String)
  CancelClusterCollapse
  ConfirmClusterCollapse(String)
}

///|
pub extend CampaignsMsg with Eq::{equal, not_equal}

///|
pub extend CampaignsMsg with @debug.Debug::{to_repr}

///|
/// Parses `?key=val&...` query suffix from a URL hash fragment (URL-as-state seam).
pub fn parse_route_query(hash : String) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  guard hash.split_once("?") is Some((_, query)) else { return out }
  for pair in query.split("&") {
    if pair.is_empty() {
      continue
    }
    match pair.split_once("=") {
      Some((k, v)) => out[k.to_owned()] = v.to_owned()
      None => out[pair.to_owned()] = ""
    }
  }
  out
}

///|
pub fn CampaignsState::staged_for(
  self : CampaignsState,
  item_id : String,
) -> @camp.StagedDecision? {
  for s in self.staged {
    if s.item_id == item_id {
      return Some(s)
    }
  }
  None
}

///|
pub fn CampaignsState::find_item(
  self : CampaignsState,
  item_id : String,
) -> @camp.CampaignItem? {
  guard self.detail is Some(d) else { return None }
  for item in d.items {
    if item.id == item_id {
      return Some(item)
    }
  }
  None
}

///|
/// Effective triage state for an item, overlaying any staged session edit.
pub fn CampaignsState::effective_triage(
  self : CampaignsState,
  item : @camp.CampaignItem,
) -> @camp.TriageState {
  match self.staged_for(item.id) {
    Some(s) => s.triage
    None => item.triage
  }
}

///|
/// Returns the ordered queue of `Needs decision` items for Inbox Triage mode.
pub fn CampaignsState::inbox_queue(
  self : CampaignsState,
) -> Array[@camp.CampaignItem] {
  guard self.detail is Some(d) else { return [] }
  let out : Array[@camp.CampaignItem] = []
  for item in d.items {
    let eff = self.effective_triage(item)
    let still_needs = if !eff.status.trim().is_empty() {
      @camp.stage_of(eff.status) == "needs_decision"
    } else {
      item.needs_decision
    }
    if still_needs || self.staged_for(item.id) is Some(_) {
      if item.needs_decision {
        out.push(item)
      }
    }
  }
  out
}

///|
/// Returns all Register items matching the active saved view and search query.
/// Zero top-20 cap — renders ALL matching items.
pub fn CampaignsState::filtered_items(
  self : CampaignsState,
) -> Array[@camp.CampaignItem] {
  guard self.detail is Some(d) else { return [] }
  let q = self.search_query.trim().to_lower()
  let out : Array[@camp.CampaignItem] = []
  for item in d.items {
    let eff = self.effective_triage(item)
    let eff_stage = if !eff.status.trim().is_empty() {
      @camp.stage_of(eff.status)
    } else {
      item.stage
    }
    let is_superseded = item.state.trim().to_lower() == "superseded" ||
      !item.merged_into.is_empty()
    let matches_filter = match self.filter {
      NeedsDecisionFilter =>
        !is_superseded && (eff_stage == "needs_decision" || item.needs_decision)
      ResurfacedFilter => !is_superseded && item.resurfaced
      AllActiveFilter => !is_superseded
      RedactedFilter => item.redacted
      AcceptedRiskFilter =>
        eff.status == "accepted_risk" || eff_stage == "accepted_risk"
      DeferredFilter => eff.status == "deferred" || eff_stage == "deferred"
      SupersededFilter => is_superseded
    }
    if !matches_filter {
      continue
    }
    if !q.is_empty() {
      let hay = (item.id +
      " " +
      item.title +
      " " +
      item.group +
      " " +
      item.repo +
      " " +
      item.severity +
      " " +
      item.tier +
      " " +
      eff.owner +
      " " +
      eff.jira_key).to_lower()
      if !hay.contains(q) {
        continue
      }
    }
    out.push(item)
  }
  out
}

///|
fn upsert_staged(
  list : Array[@camp.StagedDecision],
  next : @camp.StagedDecision,
) -> Array[@camp.StagedDecision] {
  let out : Array[@camp.StagedDecision] = []
  let mut replaced = false
  for s in list {
    if s.item_id == next.item_id {
      out.push(next)
      replaced = true
    } else {
      out.push(s)
    }
  }
  if !replaced {
    out.push(next)
  }
  out
}

///|
fn remove_staged(
  list : Array[@camp.StagedDecision],
  item_id : String,
) -> Array[@camp.StagedDecision] {
  list.filter(s => s.item_id != item_id)
}

///|
fn preview_effect_for(state : CampaignsState) -> Array[Effect] {
  if state.selected_campaign_id.is_empty() || state.staged.is_empty() {
    []
  } else {
    [
      CampaignsCall(
        PreviewCampaignSession(state.selected_campaign_id, {
          decisions: state.staged,
        }),
      ),
    ]
  }
}

///|
fn step_campaigns(model : Model, msg : CampaignsMsg) -> (Model, Array[Effect]) {
  let c = model.campaigns
  match msg {
    LoadList =>
      (
        { ..model, campaigns: { ..c, loading: true, error: "", }, },
        [CampaignsCall(FetchCampaigns)],
      )
    ListLoaded(summaries) => {
      let chosen = if !c.selected_campaign_id.is_empty() &&
        summaries.iter().any(s => s.id == c.selected_campaign_id) {
        c.selected_campaign_id
      } else if !summaries.is_empty() {
        summaries[0].id
      } else {
        ""
      }
      let next_c : CampaignsState = {
        ..c,
        loading: !chosen.is_empty(),
        error: "",
        summaries,
        selected_campaign_id: chosen,
      }
      let fx : Array[Effect] = if !chosen.is_empty() {
        [CampaignsCall(FetchCampaignDetail(chosen))]
      } else {
        []
      }
      ({ ..model, campaigns: next_c, }, fx)
    }
    ListFailed(err) =>
      ({ ..model, campaigns: { ..c, loading: false, error: err, }, }, [])
    SelectCampaign(id) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            selected_campaign_id: id,
            loading: true,
            error: "",
            selected_item_id: None,
            staged: [],
            undo_stack: [],
            preview: None,
            explain: ExplainDiffState::empty(),
            pr_refreshing: false,
            pr_last_observed_at: "",
            pr_status_notice: "",
            selected_bulk_ids: [],
            bulk_confirm_action: "",
            bulk_error: "",
            fix_run_confirm_item: "",
            fix_run_launching: false,
            fix_run_notice: "",
          },
        },
        [CampaignsCall(FetchCampaignDetail(id))],
      )
    DetailLoaded(detail) => {
      let switched_campaign = match c.detail {
        None => true
        Some(prev) => prev.summary.id != detail.summary.id
      }
      let next_sub_tab = if switched_campaign {
        if detail.summary.total_items == 0 ||
          detail.summary.needs_decision_count == 0 {
          OverviewSubTab
        } else {
          RegisterSubTab
        }
      } else {
        c.sub_tab
      }
      let next_c : CampaignsState = {
        ..c,
        loading: false,
        error: "",
        selected_campaign_id: detail.summary.id,
        sub_tab: next_sub_tab,
        detail: Some(detail),
      }
      ({ ..model, campaigns: next_c, }, [])
    }
    DetailFailed(err) =>
      ({ ..model, campaigns: { ..c, loading: false, error: err, }, }, [])
    SubTabChosen(tab) =>
      (
        { ..model, campaigns: { ..c, sub_tab: tab, }, },
        [FocusElementId(tab.id())],
      )
    FilterChosen(filter) => ({ ..model, campaigns: { ..c, filter, }, }, [])
    SearchTyped(search_query) =>
      ({ ..model, campaigns: { ..c, search_query, }, }, [])
    GroupByChosen(group_by) => ({ ..model, campaigns: { ..c, group_by, }, }, [])
    SelectItem(opt_id) => {
      let (draft, next_explain, fx) = match opt_id {
        Some(id) =>
          match c.find_item(id) {
            Some(item) => {
              let same_item = c.explain.item_id == id
              let ex = if same_item {
                c.explain
              } else {
                { ..ExplainDiffState::empty(), item_id: id, }
              }
              let lookup_fx : Array[Effect] = if !item.redacted &&
                !c.selected_campaign_id.is_empty() &&
                !same_item {
                [CampaignsCall(LookupExplainDiff(c.selected_campaign_id, id))]
              } else {
                []
              }
              (TriageDraft::of_item(item, c.staged_for(id)), ex, lookup_fx)
            }
            None => (TriageDraft::empty(), ExplainDiffState::empty(), [])
          }
        None => (TriageDraft::empty(), ExplainDiffState::empty(), [])
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            selected_item_id: opt_id,
            draft,
            explain: next_explain,
          },
        },
        fx,
      )
    }
    OpenInboxModal => {
      let queue = c.inbox_queue()
      let idx = 0
      let (draft, next_explain, fx) = if !queue.is_empty() {
        let first = queue[0]
        let ex : ExplainDiffState = {
          ..ExplainDiffState::empty(),
          item_id: first.id,
        }
        let effects : Array[Effect] = [ShowDialog(CampaignsModalElement)]
        if !first.redacted && !c.selected_campaign_id.is_empty() {
          effects.push(
            CampaignsCall(LookupExplainDiff(c.selected_campaign_id, first.id)),
          )
        }
        (TriageDraft::of_item(first, c.staged_for(first.id)), ex, effects)
      } else {
        (
          TriageDraft::empty(),
          ExplainDiffState::empty(),
          [ShowDialog(CampaignsModalElement)],
        )
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            modal_open: true,
            inbox_index: idx,
            draft,
            explain: next_explain,
          },
        },
        fx,
      )
    }
    CloseInboxModal =>
      (
        { ..model, campaigns: { ..c, modal_open: false, }, },
        [HideDialog(CampaignsModalElement)],
      )
    InboxNext => {
      let queue = c.inbox_queue()
      let n = queue.length()
      if n == 0 {
        return (model, [])
      }
      let next_idx = if c.inbox_index + 1 < n { c.inbox_index + 1 } else { 0 }
      let next_item = queue[next_idx]
      let draft = TriageDraft::of_item(next_item, c.staged_for(next_item.id))
      let next_explain : ExplainDiffState = {
        ..ExplainDiffState::empty(),
        item_id: next_item.id,
      }
      let fx : Array[Effect] = if !next_item.redacted &&
        !c.selected_campaign_id.is_empty() {
        [CampaignsCall(LookupExplainDiff(c.selected_campaign_id, next_item.id))]
      } else {
        []
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            inbox_index: next_idx,
            draft,
            explain: next_explain,
          },
        },
        fx,
      )
    }
    InboxPrev => {
      let queue = c.inbox_queue()
      let n = queue.length()
      if n == 0 {
        return (model, [])
      }
      let prev_idx = if c.inbox_index > 0 { c.inbox_index - 1 } else { n - 1 }
      let prev_item = queue[prev_idx]
      let draft = TriageDraft::of_item(prev_item, c.staged_for(prev_item.id))
      let next_explain : ExplainDiffState = {
        ..ExplainDiffState::empty(),
        item_id: prev_item.id,
      }
      let fx : Array[Effect] = if !prev_item.redacted &&
        !c.selected_campaign_id.is_empty() {
        [CampaignsCall(LookupExplainDiff(c.selected_campaign_id, prev_item.id))]
      } else {
        []
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            inbox_index: prev_idx,
            draft,
            explain: next_explain,
          },
        },
        fx,
      )
    }
    InboxChooseAction(action) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            draft: { ..c.draft, pending_action: action, validation_error: "", },
          },
        },
        [],
      )
    DraftOwnerTyped(owner) =>
      ({ ..model, campaigns: { ..c, draft: { ..c.draft, owner, }, }, }, [])
    DraftJiraKeyTyped(jira_key) =>
      ({ ..model, campaigns: { ..c, draft: { ..c.draft, jira_key, }, }, }, [])
    DraftDuplicateOfTyped(duplicate_of) =>
      (
        { ..model, campaigns: { ..c, draft: { ..c.draft, duplicate_of, }, }, },
        [],
      )
    DraftReasonTyped(reason) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            draft: { ..c.draft, reason, validation_error: "", },
          },
        },
        [],
      )
    DraftExpiresOnTyped(expires_on) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            draft: { ..c.draft, expires_on, validation_error: "", },
          },
        },
        [],
      )
    StageDecision(item_id, status) => {
      guard c.find_item(item_id) is Some(item) else { return (model, []) }
      let prev = c.staged_for(item_id)
      let base_ext = match prev {
        Some(p) => p.triage.extended_count
        None => item.triage.extended_count
      }
      let base_ver = match prev {
        Some(p) => p.triage.verification
        None => item.triage.verification
      }
      let next_triage : @camp.TriageState = {
        status,
        owner: c.draft.owner,
        jira_key: c.draft.jira_key,
        duplicate_of: if status == "duplicate" {
          c.draft.duplicate_of
        } else {
          ""
        },
        reason: c.draft.reason,
        expires_on: if status == "accepted_risk" {
          c.draft.expires_on
        } else {
          ""
        },
        extended_count: if status == "accepted_risk" {
          base_ext
        } else {
          0
        },
        decided_on: Some({
          tier: item.tier,
          severity: item.severity,
          support_weight: item.support_weight,
        }),
        verification: base_ver,
      }
      let errs = @camp.validate_decision(item, next_triage)
      if !errs.is_empty() {
        return (
          {
            ..model,
            campaigns: {
              ..c,
              draft: {
                ..c.draft,
                pending_action: status,
                validation_error: errs.join(" "),
              },
            },
          },
          [],
        )
      }
      let decision : @camp.StagedDecision = {
        item_id: item.id,
        rel_path: item.rel_path,
        expected_fingerprint: item.fingerprint,
        triage: next_triage,
      }
      let next_staged = upsert_staged(c.staged, decision)
      let next_undo = c.undo_stack.copy()
      next_undo.push({ changes: [(item.id, prev)], })
      let mut next_idx = c.inbox_index
      let mut next_draft = {
        ..c.draft,
        pending_action: status,
        validation_error: "",
      }
      if c.modal_open {
        let queue = c.inbox_queue()
        if queue.length() > 1 {
          next_idx = if c.inbox_index + 1 < queue.length() {
            c.inbox_index + 1
          } else {
            0
          }
          let next_item = queue[next_idx]
          next_draft = TriageDraft::of_item(
            next_item,
            { ..c, staged: next_staged, }.staged_for(next_item.id),
          )
        }
      }
      let next_c : CampaignsState = {
        ..c,
        staged: next_staged,
        undo_stack: next_undo,
        inbox_index: next_idx,
        draft: next_draft,
        preview_loading: true,
        last_commit: None,
      }
      ({ ..model, campaigns: next_c, }, preview_effect_for(next_c))
    }
    ExtendCommitment(item_id) => {
      guard c.find_item(item_id) is Some(item) else { return (model, []) }
      let prev = c.staged_for(item_id)
      let current = c.effective_triage(item)
      let next_ext = current.extended_count + 1
      let next_triage : @camp.TriageState = {
        ..current,
        status: "accepted_risk",
        reason: if !c.draft.reason.trim().is_empty() {
          c.draft.reason
        } else {
          ""
        },
        expires_on: if !c.draft.expires_on.trim().is_empty() {
          c.draft.expires_on
        } else {
          current.expires_on
        },
        extended_count: next_ext,
      }
      let errs = @camp.validate_decision(item, next_triage, is_extension=true)
      if !errs.is_empty() {
        return (
          {
            ..model,
            campaigns: {
              ..c,
              draft: { ..c.draft, validation_error: errs.join(" "), },
            },
          },
          [],
        )
      }
      let decision : @camp.StagedDecision = {
        item_id: item.id,
        rel_path: item.rel_path,
        expected_fingerprint: item.fingerprint,
        triage: next_triage,
      }
      let next_staged = upsert_staged(c.staged, decision)
      let next_undo = c.undo_stack.copy()
      next_undo.push({ changes: [(item.id, prev)], })
      let next_c : CampaignsState = {
        ..c,
        staged: next_staged,
        undo_stack: next_undo,
        draft: { ..c.draft, validation_error: "", },
        preview_loading: true,
      }
      ({ ..model, campaigns: next_c, }, preview_effect_for(next_c))
    }
    UndoLastDecision => {
      if c.undo_stack.is_empty() {
        return (model, [])
      }
      let next_undo = c.undo_stack.copy()
      guard next_undo.pop() is Some(entry) else { return (model, []) }
      let mut next_staged = c.staged
      for i = entry.changes.length() - 1; i >= 0; i = i - 1 {
        let (item_id, previous) = entry.changes[i]
        next_staged = match previous {
          Some(prev) => upsert_staged(next_staged, prev)
          None => remove_staged(next_staged, item_id)
        }
      }
      let next_c : CampaignsState = {
        ..c,
        staged: next_staged,
        undo_stack: next_undo,
        preview: if next_staged.is_empty() {
          None
        } else {
          c.preview
        },
        preview_loading: !next_staged.is_empty(),
      }
      ({ ..model, campaigns: next_c, }, preview_effect_for(next_c))
    }
    ClearStaged =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            staged: [],
            undo_stack: [],
            preview: None,
            preview_loading: false,
          },
        },
        [],
      )
    PreviewLoaded(preview) =>
      (
        {
          ..model,
          campaigns: { ..c, preview: Some(preview), preview_loading: false, },
        },
        [],
      )
    PreviewFailed(err) =>
      (
        { ..model, campaigns: { ..c, preview_loading: false, error: err, }, },
        [],
      )
    CommitRequested => {
      if c.selected_campaign_id.is_empty() ||
        c.staged.is_empty() ||
        c.committing {
        return (model, [])
      }
      let write_mode = match c.detail {
        Some(d) => d.summary.write_mode
        None => "local-commit"
      }
      (
        { ..model, campaigns: { ..c, committing: true, error: "", }, },
        [
          CampaignsCall(
            CommitCampaignSession(c.selected_campaign_id, {
              decisions: c.staged,
              write_mode,
            }),
          ),
        ],
      )
    }
    CommitReplied(res) =>
      if res.ok {
        let next_c : CampaignsState = {
          ..c,
          committing: false,
          staged: [],
          undo_stack: [],
          preview: None,
          last_commit: Some(res),
          error: "",
        }
        let fx : Array[Effect] = if !c.selected_campaign_id.is_empty() {
          [CampaignsCall(FetchCampaignDetail(c.selected_campaign_id))]
        } else {
          []
        }
        ({ ..model, campaigns: next_c, }, fx)
      } else {
        (
          {
            ..model,
            campaigns: {
              ..c,
              committing: false,
              last_commit: Some(res),
              error: res.error,
            },
          },
          [],
        )
      }
    CommitFailed(err) =>
      ({ ..model, campaigns: { ..c, committing: false, error: err, }, }, [])
    CopyCommitmentText(text, btn_id) => (model, [CopyText(text, btn_id)])
    ExplainDiffLookupLoaded(item_id, report) => {
      guard item_id == c.explain.item_id else { return (model, []) }
      let next_mode = if !report.mode.is_empty() {
        report.mode
      } else {
        c.explain.mode
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            explain: {
              ..c.explain,
              mode: next_mode,
              report: Some(report),
              error: "",
            },
          },
        },
        [],
      )
    }
    ExplainDiffLookupFailed(item_id, _err) => {
      guard item_id == c.explain.item_id else { return (model, []) }
      (model, [])
    }
    ExplainDiffRequested(item_id, mode, force) => {
      guard !c.selected_campaign_id.is_empty() else { return (model, []) }
      guard c.find_item(item_id) is Some(item) else { return (model, []) }
      // Client-side hard-lock: never request diff explanation for redacted items.
      guard !item.redacted else { return (model, []) }
      let staged_triage = c.staged_for(item_id).map(s => s.triage)
      let req : @camp.ExplainDiffRequest = {
        mode,
        force,
        allow_fallback: true,
        expected_fingerprint: item.fingerprint,
        staged_triage,
      }
      let prev_report = if c.explain.item_id == item_id {
        c.explain.report
      } else {
        None
      }
      let next_explain : ExplainDiffState = {
        item_id,
        loading: true,
        mode,
        viewer_open: true,
        show_source: false,
        error: "",
        report: prev_report,
      }
      (
        { ..model, campaigns: { ..c, explain: next_explain, }, },
        [
          ShowDialog(CampaignsExplainModalElement),
          CampaignsCall(
            GenerateExplainDiff(c.selected_campaign_id, item_id, req),
          ),
        ],
      )
    }
    ExplainDiffLoaded(item_id, report) => {
      guard item_id == c.explain.item_id else { return (model, []) }
      let next_mode = if !report.mode.is_empty() {
        report.mode
      } else {
        c.explain.mode
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            explain: {
              ..c.explain,
              loading: false,
              mode: next_mode,
              error: "",
              report: Some(report),
            },
          },
        },
        [],
      )
    }
    ExplainDiffFailed(item_id, err) => {
      guard item_id == c.explain.item_id else { return (model, []) }
      (
        {
          ..model,
          campaigns: {
            ..c,
            explain: { ..c.explain, loading: false, error: err, },
          },
        },
        [],
      )
    }
    OpenExplainViewer =>
      (
        {
          ..model,
          campaigns: { ..c, explain: { ..c.explain, viewer_open: true, }, },
        },
        [ShowDialog(CampaignsExplainModalElement)],
      )
    CloseExplainViewer =>
      (
        {
          ..model,
          campaigns: { ..c, explain: { ..c.explain, viewer_open: false, }, },
        },
        [HideDialog(CampaignsExplainModalElement)],
      )
    ToggleExplainSource =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            explain: { ..c.explain, show_source: !c.explain.show_source, },
          },
        },
        [],
      )
    ExplainModeChosen(mode) =>
      ({ ..model, campaigns: { ..c, explain: { ..c.explain, mode, }, }, }, [])
    CopyExplainText(text, btn_id) => (model, [CopyText(text, btn_id)])
    OpenContextLink(link) => step_open_context_link(model, link)
    JumpToRegisterFilter(filter) =>
      (
        {
          ..model,
          campaigns: { ..c, sub_tab: RegisterSubTab, filter, search_query: "", },
        },
        [FocusElementId(RegisterSubTab.id())],
      )
    JumpToRegisterBucket(group_by, query) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            sub_tab: RegisterSubTab,
            filter: AllActiveFilter,
            group_by,
            search_query: query,
          },
        },
        [FocusElementId(RegisterSubTab.id())],
      )
    JumpToCommitments =>
      (
        { ..model, campaigns: { ..c, sub_tab: CommitmentsSubTab, }, },
        [FocusElementId(CommitmentsSubTab.id())],
      )
    JumpToOverviewSection(heading_id) =>
      (
        { ..model, campaigns: { ..c, sub_tab: OverviewSubTab, }, },
        [FocusElementId(heading_id)],
      )
    RefreshPrStatusesRequested(force) => {
      guard !c.selected_campaign_id.is_empty() && !c.pr_refreshing else {
        return (model, [])
      }
      (
        {
          ..model,
          campaigns: { ..c, pr_refreshing: true, pr_status_notice: "", },
        },
        [
          CampaignsCall(
            RefreshPrStatuses(c.selected_campaign_id, { force, pr_urls: [], }),
          ),
        ],
      )
    }
    PrStatusesLoaded(resp) => {
      let updated_detail = match c.detail {
        None => None
        Some(d) => {
          let next_items = d.items
            .iter()
            .map(item => {
              if item.redacted {
                item
              } else {
                let url = item.fix_pr.trim().to_owned()
                match resp.statuses.get(url) {
                  Some(snap) => { ..item, pr_status: Some(snap), }
                  None => item
                }
              }
            })
            .collect()
          let next_commitments = d.commitments
            .iter()
            .map(row => {
              if row.redacted {
                row
              } else {
                let url = row.pr_url.trim().to_owned()
                match resp.statuses.get(url) {
                  Some(snap) => { ..row, pr_status: Some(snap), }
                  None => row
                }
              }
            })
            .collect()
          Some({ ..d, items: next_items, commitments: next_commitments, })
        }
      }
      let notice = if !resp.error.is_empty() {
        "PR refresh degraded (showing cached status where available): " +
        resp.error
      } else {
        ""
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            pr_refreshing: false,
            pr_last_observed_at: resp.observed_at,
            pr_status_notice: notice,
            detail: updated_detail,
          },
        },
        [],
      )
    }
    PrStatusesFailed(err) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            pr_refreshing: false,
            pr_status_notice: "PR status refresh failed: " + err,
          },
        },
        [],
      )
    ToggleBulkSelect(item_id) => {
      let next_ids = if c.selected_bulk_ids.contains(item_id) {
        c.selected_bulk_ids.filter(id => id != item_id)
      } else {
        let copy = c.selected_bulk_ids.copy()
        copy.push(item_id)
        copy
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            selected_bulk_ids: next_ids,
            bulk_confirm_action: "",
            bulk_error: "",
          },
        },
        [],
      )
    }
    ToggleBulkSelectAllVisible => {
      let visible = c.filtered_items()
      let all_selected = !visible.is_empty() &&
        visible.iter().all(it => c.selected_bulk_ids.contains(it.id))
      let next_ids : Array[String] = if all_selected {
        []
      } else {
        visible.iter().map(it => it.id).collect()
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            selected_bulk_ids: next_ids,
            bulk_confirm_action: "",
            bulk_error: "",
          },
        },
        [],
      )
    }
    ClearBulkSelection =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            selected_bulk_ids: [],
            bulk_confirm_action: "",
            bulk_error: "",
            fix_run_confirm_item: "",
            fix_run_launching: false,
            fix_run_notice: "",
          },
        },
        [],
      )
    BulkActionRequested(action) =>
      if c.selected_bulk_ids.is_empty() {
        (model, [])
      } else if c.selected_bulk_ids.length() > 3 {
        (
          {
            ..model,
            campaigns: { ..c, bulk_confirm_action: action, bulk_error: "", },
          },
          [],
        )
      } else {
        apply_bulk_triage_action(model, action)
      }
    BulkActionConfirmed(action) => apply_bulk_triage_action(model, action)
    BulkActionCancelled =>
      (
        {
          ..model,
          campaigns: { ..c, bulk_confirm_action: "", bulk_error: "", },
        },
        [],
      )
    JournalFilterChosen(kind) =>
      ({ ..model, campaigns: { ..c, journal_kind_filter: kind, }, }, [])
    JournalSearchTyped(q) =>
      ({ ..model, campaigns: { ..c, journal_search: q, }, }, [])
    MarkCursorCaughtUp => {
      guard !c.selected_campaign_id.is_empty() && !c.cursor_saving else {
        return (model, [])
      }
      let (head_sha, mode) = match c.detail {
        Some(d) => (d.history.head_sha, d.history.delta.compare_mode)
        None => ("", "cursor")
      }
      (
        { ..model, campaigns: { ..c, cursor_saving: true, }, },
        [
          CampaignsCall(
            UpdateCursor(c.selected_campaign_id, {
              head_sha,
              compare_mode: mode,
            }),
          ),
        ],
      )
    }
    ToggleCursorCompareMode => {
      guard !c.selected_campaign_id.is_empty() && !c.cursor_saving else {
        return (model, [])
      }
      let (cursor_sha, next_mode) = match c.detail {
        Some(d) =>
          (
            d.history.delta.cursor_sha,
            if d.history.delta.compare_mode == "last_export" {
              "cursor"
            } else {
              "last_export"
            },
          )
        None => ("", "last_export")
      }
      (
        { ..model, campaigns: { ..c, cursor_saving: true, }, },
        [
          CampaignsCall(
            UpdateCursor(c.selected_campaign_id, {
              head_sha: cursor_sha,
              compare_mode: next_mode,
            }),
          ),
        ],
      )
    }
    CursorUpdated(resp) => {
      let next_detail = match c.detail {
        Some(d) => Some({ ..d, history: { ..d.history, delta: resp.delta, }, })
        None => None
      }
      (
        {
          ..model,
          campaigns: { ..c, cursor_saving: false, detail: next_detail, },
        },
        [],
      )
    }
    CursorUpdateFailed(err) =>
      ({ ..model, campaigns: { ..c, cursor_saving: false, error: err, }, }, [])
    RequestFixRunConfirm(item_id) => {
      guard c.find_item(item_id) is Some(item) && !item.redacted else {
        return (model, [])
      }
      (
        {
          ..model,
          campaigns: { ..c, fix_run_confirm_item: item_id, fix_run_notice: "", },
        },
        [],
      )
    }
    CancelFixRunConfirm =>
      (
        {
          ..model,
          campaigns: { ..c, fix_run_confirm_item: "", fix_run_notice: "", },
        },
        [],
      )
    ConfirmFixRunLaunch(item_id) => {
      guard !c.selected_campaign_id.is_empty() && !c.fix_run_launching else {
        return (model, [])
      }
      guard c.find_item(item_id) is Some(item) && !item.redacted else {
        return (model, [])
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            fix_run_confirm_item: "",
            fix_run_launching: true,
            fix_run_notice: "",
          },
        },
        [
          CampaignsCall(
            LaunchFixRun(c.selected_campaign_id, item_id, {
              confirmed: true,
              workflow: "",
            }),
          ),
        ],
      )
    }
    FixRunLaunchReplied(item_id, res) =>
      if res.ok {
        let fx : Array[Effect] = if !c.selected_campaign_id.is_empty() {
          [CampaignsCall(FetchCampaignDetail(c.selected_campaign_id))]
        } else {
          []
        }
        (
          {
            ..model,
            campaigns: {
              ..c,
              fix_run_launching: false,
              fix_run_notice: "Launched live run \{res.run_id} (\{res.workflow} · \{res.stage}) for \{item_id}.",
            },
          },
          fx,
        )
      } else {
        (
          {
            ..model,
            campaigns: {
              ..c,
              fix_run_launching: false,
              fix_run_notice: res.error,
            },
          },
          [],
        )
      }
    FixRunLaunchFailed(_item_id, err) =>
      (
        {
          ..model,
          campaigns: { ..c, fix_run_launching: false, fix_run_notice: err, },
        },
        [],
      )
    JumpToItemInRegister(item_id) => {
      let draft = match c.find_item(item_id) {
        Some(it) => TriageDraft::of_item(it, c.staged_for(item_id))
        None => TriageDraft::empty()
      }
      (
        {
          ..model,
          campaigns: {
            ..c,
            sub_tab: RegisterSubTab,
            filter: AllActiveFilter,
            search_query: "",
            selected_item_id: Some(item_id),
            draft,
          },
        },
        [FocusElementId(RegisterSubTab.id())],
      )
    }
    DraftVerifyEvidenceTyped(v) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            draft: { ..c.draft, verify_evidence: v, validation_error: "", },
          },
        },
        [],
      )
    DraftVerifyByTyped(v) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            draft: { ..c.draft, verify_by: v, validation_error: "", },
          },
        },
        [],
      )
    DraftVerifyDeployShaTyped(v) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            draft: { ..c.draft, verify_deploy_sha: v, validation_error: "", },
          },
        },
        [],
      )
    DraftVerifyNoteTyped(v) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            draft: { ..c.draft, verify_note: v, validation_error: "", },
          },
        },
        [],
      )
    StageVerification(item_id) => {
      guard c.find_item(item_id) is Some(item) else { return (model, []) }
      let (req_method, _) = @camp.verification_policy_for_kind(item.kind)
      let today = match c.detail {
        Some(d) if !d.history.generated_at.is_empty() => d.history.generated_at
        _ => ""
      }
      let att : @camp.VerificationAttestation = {
        method_: req_method,
        validation_evidence: c.draft.verify_evidence.trim().to_owned(),
        verified_by: c.draft.verify_by.trim().to_owned(),
        verified_at: today,
        deploy_sha: c.draft.verify_deploy_sha.trim().to_owned(),
        note: c.draft.verify_note.trim().to_owned(),
      }
      let prev = c.staged_for(item_id)
      let eff = c.effective_triage(item)
      let next_triage : @camp.TriageState = {
        ..eff,
        status: "verified",
        verification: Some(att),
      }
      let errs = @camp.validate_decision(item, next_triage)
      if !errs.is_empty() {
        return (
          {
            ..model,
            campaigns: {
              ..c,
              draft: { ..c.draft, validation_error: errs.join(" "), },
            },
          },
          [],
        )
      }
      let dec : @camp.StagedDecision = {
        item_id: item.id,
        rel_path: item.rel_path,
        expected_fingerprint: item.fingerprint,
        triage: next_triage,
      }
      let next_staged = upsert_staged(c.staged, dec)
      let next_undo = c.undo_stack.copy()
      next_undo.push({ changes: [(item.id, prev)], })
      let next_c : CampaignsState = {
        ..c,
        staged: next_staged,
        undo_stack: next_undo,
        draft: { ..c.draft, validation_error: "", },
        preview_loading: true,
        last_commit: None,
      }
      ({ ..model, campaigns: next_c, }, preview_effect_for(next_c))
    }
    OpenClusterCollapse(rc_id, default_target) =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            cluster_collapse_rc: rc_id,
            cluster_collapse_target: default_target,
            bulk_error: "",
          },
        },
        [],
      )
    ClusterCollapseTargetChosen(target_id) =>
      (
        { ..model, campaigns: { ..c, cluster_collapse_target: target_id, }, },
        [],
      )
    CancelClusterCollapse =>
      (
        {
          ..model,
          campaigns: {
            ..c,
            cluster_collapse_rc: "",
            cluster_collapse_target: "",
          },
        },
        [],
      )
    ConfirmClusterCollapse(rc_id) => {
      guard c.detail is Some(detail) && !c.cluster_collapse_target.is_empty() else {
        return (model, [])
      }
      let target_id = c.cluster_collapse_target
      let members : Array[@camp.CampaignItem] = []
      for item in detail.items {
        // Strict D15 safety gate: ONLY explicit root_cause_id clusters may collapse!
        if item.root_cause_id == rc_id &&
          item.root_cause_tier.trim().to_lower() != "inferred" &&
          item.id != target_id {
          members.push(item)
        }
      }
      if members.is_empty() {
        return (
          {
            ..model,
            campaigns: {
              ..c,
              cluster_collapse_rc: "",
              cluster_collapse_target: "",
            },
          },
          [],
        )
      }
      let mut next_staged = c.staged
      let undo_changes : Array[(String, @camp.StagedDecision?)] = []
      for item in members {
        let prev = { ..c, staged: next_staged, }.staged_for(item.id)
        let eff = { ..c, staged: next_staged, }.effective_triage(item)
        let next_triage : @camp.TriageState = {
          ..eff,
          status: "duplicate",
          duplicate_of: target_id,
          reason: "Collapsed explicit root-cause cluster \{rc_id} into \{target_id}",
          decided_on: Some({
            tier: item.tier,
            severity: item.severity,
            support_weight: item.support_weight,
          }),
        }
        undo_changes.push((item.id, prev))
        next_staged = upsert_staged(next_staged, {
          item_id: item.id,
          rel_path: item.rel_path,
          expected_fingerprint: item.fingerprint,
          triage: next_triage,
        })
      }
      let next_undo = c.undo_stack.copy()
      next_undo.push({ changes: undo_changes, })
      let next_c : CampaignsState = {
        ..c,
        staged: next_staged,
        undo_stack: next_undo,
        cluster_collapse_rc: "",
        cluster_collapse_target: "",
        preview_loading: true,
        last_commit: None,
      }
      ({ ..model, campaigns: next_c, }, preview_effect_for(next_c))
    }
  }
}

///|
/// Applies a manual multi-select bulk triage action across `selected_bulk_ids`,
/// validating every item before staging and pushing ONE atomic UndoEntry.
fn apply_bulk_triage_action(
  model : Model,
  action : String,
) -> (Model, Array[Effect]) {
  let c = model.campaigns
  guard !c.selected_bulk_ids.is_empty() else { return (model, []) }
  let pending : Array[(@camp.CampaignItem, @camp.TriageState)] = []
  let errors : Array[String] = []
  for id in c.selected_bulk_ids {
    guard c.find_item(id) is Some(item) else { continue }
    let eff = c.effective_triage(item)
    let next_triage : @camp.TriageState = if action == "assign_owner" {
      let new_owner = c.draft.owner.trim().to_owned()
      if new_owner.is_empty() {
        errors.push("Owner cannot be empty for bulk assignment.")
        break
      }
      { ..eff, owner: new_owner, }
    } else {
      let next_owner = if !c.draft.owner.trim().is_empty() {
        c.draft.owner.trim().to_owned()
      } else {
        eff.owner
      }
      {
        status: action,
        owner: next_owner,
        jira_key: eff.jira_key,
        duplicate_of: if action == "duplicate" {
          c.draft.duplicate_of.trim().to_owned()
        } else {
          ""
        },
        reason: c.draft.reason,
        expires_on: if action == "accepted_risk" {
          c.draft.expires_on
        } else {
          ""
        },
        extended_count: if action == "accepted_risk" {
          eff.extended_count
        } else {
          0
        },
        decided_on: Some({
          tier: item.tier,
          severity: item.severity,
          support_weight: item.support_weight,
        }),
        verification: eff.verification,
      }
    }
    let item_errs = @camp.validate_decision(item, next_triage)
    if !item_errs.is_empty() {
      errors.push("\{item.id}: " + item_errs.join(" "))
    } else {
      pending.push((item, next_triage))
    }
  }
  if !errors.is_empty() || pending.is_empty() {
    let msg = if errors.is_empty() {
      "No valid items selected for bulk action."
    } else {
      errors[0]
    }
    return (
      {
        ..model,
        campaigns: { ..c, bulk_confirm_action: "", bulk_error: msg, },
      },
      [],
    )
  }
  let mut next_staged = c.staged
  let undo_changes : Array[(String, @camp.StagedDecision?)] = []
  for pair in pending {
    let (item, triage) = pair
    let prev = { ..c, staged: next_staged, }.staged_for(item.id)
    undo_changes.push((item.id, prev))
    let dec : @camp.StagedDecision = {
      item_id: item.id,
      rel_path: item.rel_path,
      expected_fingerprint: item.fingerprint,
      triage,
    }
    next_staged = upsert_staged(next_staged, dec)
  }
  let next_undo = c.undo_stack.copy()
  next_undo.push({ changes: undo_changes, })
  let next_c : CampaignsState = {
    ..c,
    staged: next_staged,
    undo_stack: next_undo,
    selected_bulk_ids: [],
    bulk_confirm_action: "",
    bulk_error: "",
    preview_loading: true,
    last_commit: None,
  }
  ({ ..model, campaigns: next_c, }, preview_effect_for(next_c))
}

///|
/// Routes a clickable Mission Control context link to its native surface,
/// switching workspaces when `cross_workspace`, bypassing `ProcessViewChosen`
/// strip guards for Automations, and ensuring Planning/KB state is loaded.
fn step_open_context_link(
  model : Model,
  link : @camp.ResolvedCampaignLink,
) -> (Model, Array[Effect]) {
  guard link.is_navigable() else { return (model, []) }
  let mut cur = model
  let fx : Array[Effect] = []
  let target_ws_ref : @app.WorkspaceRef? = if !link.workspace_project.is_empty() &&
    !link.workspace_name.is_empty() {
    let proj_opt : @app.ProjectId? = Some(
      @app.ProjectId(link.workspace_project),
    ) catch {
      _ => None
    }
    let ws_opt : @app.WorkspaceId? = Some(@app.WorkspaceId(link.workspace_name)) catch {
      _ => None
    }
    match (proj_opt, ws_opt) {
      (Some(project), Some(workspace)) => Some({ project, workspace, })
      _ => None
    }
  } else {
    None
  }
  if target_ws_ref is Some(ws_ref) && cur.active_workspace_ref() != Some(ws_ref) {
    let (switched, sw_fx) = cur.show_workspace(
      ws_ref.project,
      ws_ref.workspace,
      record=true,
    )
    cur = switched
    fx.append(sw_fx)
  }
  let leave_campaigns = fn(m : Model) -> Model {
    { ..m, campaigns: { ..m.campaigns, active_tab: false, }, }
  }
  match link.kind {
    "roadmap" => {
      let (planned, plan_fx) = cur.show_delivery_plans(false)
      let doc_name = if !link.target_id.is_empty() {
        link.target_id
      } else {
        link.target_ref
      }
      let next = {
        ..leave_campaigns(planned),
        roadmap: {
          ..planned.roadmap,
          selected_workspace: match target_ws_ref {
            Some(ws) => Some(ws)
            None => planned.active_workspace_ref()
          },
          roadmap: Some(doc_name),
          milestone: None,
        },
      }
      let (loaded, load_fx) = next.read_delivery(force=false)
      fx.append(plan_fx)
      fx.append(load_fx)
      fx.push(FocusElementId(main_title_id))
      (loaded, fx)
    }
    "milestone" => {
      let (planned, plan_fx) = cur.show_delivery_plans(true)
      let doc_name = if !link.target_id.is_empty() {
        link.target_id
      } else {
        link.target_ref
      }
      let next = {
        ..leave_campaigns(planned),
        roadmap: {
          ..planned.roadmap,
          selected_workspace: match target_ws_ref {
            Some(ws) => Some(ws)
            None => planned.active_workspace_ref()
          },
          milestone: Some(doc_name),
          work_filter: WorkItems,
        },
      }
      let (loaded, load_fx) = next.read_delivery(force=false)
      fx.append(plan_fx)
      fx.append(load_fx)
      fx.push(FocusElementId(delivery_milestone_title_id))
      (loaded, fx)
    }
    "workstream" =>
      if !link.bundle_label.is_empty() && !link.document_path.is_empty() {
        let (opened, open_fx) = step_alone(
          leave_campaigns(cur),
          ProductsOpenLinkedDocument(
            Some(link.bundle_label),
            link.document_path,
          ),
        )
        fx.append(open_fx)
        (opened, fx)
      } else {
        let (planned, plan_fx) = cur.show_delivery_plans(false)
        let (loaded, load_fx) = leave_campaigns(planned).read_delivery(
          force=false,
        )
        fx.append(plan_fx)
        fx.append(load_fx)
        (loaded, fx)
      }
    "knowledge" | "runbook" => {
      let bundle_opt = if link.bundle_label.is_empty() {
        None
      } else {
        Some(link.bundle_label)
      }
      let doc_path = if link.document_path.is_empty() {
        link.target_ref
      } else {
        link.document_path
      }
      let (opened, open_fx) = step_alone(
        leave_campaigns(cur),
        ProductsOpenLinkedDocument(bundle_opt, doc_path),
      )
      fx.append(open_fx)
      (opened, fx)
    }
    "intent" => {
      let (moved, nav_fx) = leave_campaigns(cur).do_action(
        SelectStripItem(Intent),
      )
      fx.append(nav_fx)
      if !link.target_id.is_empty() {
        let (sel, sel_fx) = step_alone(
          moved,
          LiveIntentSelected(link.target_id),
        )
        fx.append(sel_fx)
        (sel, fx)
      } else {
        (moved, fx)
      }
    }
    "spec" => {
      let (moved, nav_fx) = leave_campaigns(cur).do_action(
        SelectStripItem(Intent),
      )
      fx.append(nav_fx)
      ({ ..moved, plan_view: Specs, }, fx)
    }
    "product" =>
      if !link.document_path.is_empty() {
        let bundle_opt = if link.bundle_label.is_empty() {
          None
        } else {
          Some(link.bundle_label)
        }
        let (opened, open_fx) = step_alone(
          leave_campaigns(cur),
          ProductsOpenLinkedDocument(bundle_opt, link.document_path),
        )
        fx.append(open_fx)
        (opened, fx)
      } else {
        let (moved, nav_fx) = leave_campaigns(cur).do_action(
          SelectStripItem(Products),
        )
        fx.append(nav_fx)
        (moved, fx)
      }
    "automation" => {
      // Bypass `ProcessViewChosen` strip guard by invoking `show_process` directly!
      let next = leave_campaigns(cur).show_process(Automation)
      (next, fx)
    }
    _ => (model, [])
  }
}
