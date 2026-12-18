///|
/// A server in memory. It keeps each call until the test answers it.
priv struct TestApp {
  calls : Array[TestCall]
}

///|
priv struct TestCall {
  route : String
  request : String
  success : (String) -> Unit
  failure : (String) -> Unit
}

///|
fn[T : @json.FromJson] decode_or_fail(
  raw : String,
  on_ok : (T) -> Unit,
  on_err : (String) -> Unit,
) -> Unit {
  let json = @json.parse(raw) catch {
    err => {
      on_err("Mission Control sent data that this page does not know: \{err}")
      return
    }
  }
  let value : T = @json.from_json(json) catch {
    err => {
      on_err("Mission Control sent data that this page does not know: \{err}")
      return
    }
  }
  on_ok(value)
}

///|
fn TestApp::record_call(
  self : TestApp,
  call : ServerCall,
  send : (Msg) -> Unit,
) -> Unit {
  let failed = msg => send(CallFailed(msg))
  match call {
    GovernanceCall(_epoch, rpc) => {
      let (route, req_json) = match rpc {
        ListAttestations(r) =>
          (@app.wire_name("attest_list"), ToJson::to_json(r).stringify())
        VerifyAttestation(r) =>
          (@app.wire_name("attest_verify"), ToJson::to_json(r).stringify())
        RecordAttestation(r) =>
          (@app.wire_name("attest_record"), ToJson::to_json(r).stringify())
        RevokeAttestation(r) =>
          (@app.wire_name("attest_revoke"), ToJson::to_json(r).stringify())
        ListFlags(r) =>
          (@app.wire_name("flag_list"), ToJson::to_json(r).stringify())
        EvaluateFlag(r) =>
          (@app.wire_name("flag_evaluate"), ToJson::to_json(r).stringify())
        EnableFlag(r) =>
          (@app.wire_name("flag_enable"), ToJson::to_json(r).stringify())
        DisableFlag(r) =>
          (@app.wire_name("flag_disable"), ToJson::to_json(r).stringify())
        ReadReleaseStatus(r) =>
          (@app.wire_name("release_status"), ToJson::to_json(r).stringify())
      }
      self.calls.push({
        route,
        request: req_json,
        success: _ => (),
        failure: failed,
      })
    }
    GitHub(epoch, intent) =>
      self.calls.push({
        route: "/api/account/github",
        request: intent.body().stringify(),
        success: raw => {
          let answer = Some(@app.GitHubAnswer::parse(@json.parse(raw))) catch {
            _ => None
          }
          send(SetupChanged(GitHubReply(epoch, answer)))
        },
        failure: _ => send(SetupChanged(GitHubReply(epoch, None))),
      })
    ImprovementCall(input) =>
      self.calls.push({
        route: @app.wire_name("improvements"),
        request: ToJson::to_json(input).stringify(),
        success: raw => {
          decode_or_fail(raw, r => send(Improvements(Returned(input, Ok(r)))), e => {
            send(Improvements(Returned(input, Err(e))))
          })
        },
        failure: e => send(Improvements(Returned(input, Err(e)))),
      })
    AutomationCall(seq, operation) => {
      let received = (reply : AutomationReply) => {
        send(Automation(Reply(seq, reply)))
      }
      let failure = msg => received(Failed(msg))
      match operation {
        Inspect(input) =>
          self.calls.push({
            route: @app.wire_name("read_triggers"),
            request: ToJson::to_json(input).stringify(),
            success: raw => {
              decode_or_fail(raw, v => received(Entries(v)), failure)
            },
            failure,
          })
        Simulate(input) =>
          self.calls.push({
            route: @app.wire_name("simulate_trigger"),
            request: ToJson::to_json(input).stringify(),
            success: raw => {
              decode_or_fail(raw, v => received(Simulation(v)), failure)
            },
            failure,
          })
        ReviewFile(input) =>
          self.calls.push({
            route: @app.wire_name("preview_trigger_edit"),
            request: ToJson::to_json(input).stringify(),
            success: raw => {
              decode_or_fail(raw, v => received(Comparison(v)), failure)
            },
            failure,
          })
        SaveFile(input) =>
          self.calls.push({
            route: @app.wire_name("save_trigger_edit"),
            request: ToJson::to_json(input).stringify(),
            success: raw => {
              decode_or_fail(raw, v => received(Receipt(v)), failure)
            },
            failure,
          })
        ReviewAdoption(input) =>
          self.calls.push({
            route: @app.wire_name("preview_adoption"),
            request: ToJson::to_json(input).stringify(),
            success: raw => {
              decode_or_fail(raw, v => received(Impact(v)), failure)
            },
            failure,
          })
        Control(input) =>
          self.calls.push({
            route: @app.wire_name("control_trigger"),
            request: ToJson::to_json(input).stringify(),
            success: raw => {
              decode_or_fail(raw, v => received(Receipt(v)), failure)
            },
            failure,
          })
      }
    }
    ReadPlanning(call, request) =>
      self.calls.push({
        route: @app.wire_name("list_planning"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => {
              send(
                Roadmap(
                  PlanningListed(
                    request.workspace.workspace,
                    request.scope,
                    call,
                    Ok(v),
                  ),
                ),
              )
            },
            msg => {
              send(
                Roadmap(
                  PlanningListed(
                    request.workspace.workspace,
                    request.scope,
                    call,
                    Err(msg),
                  ),
                ),
              )
            },
          )
        },
        failure: msg => {
          send(
            Roadmap(
              PlanningListed(
                request.workspace.workspace,
                request.scope,
                call,
                Err(msg),
              ),
            ),
          )
        },
      })
    RefreshMapped(call, request) =>
      self.calls.push({
        route: @app.wire_name("refresh_counterparts"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => {
              send(Roadmap(Mapping(Refreshed(call, request.workspace, Ok(v)))))
            },
            why => {
              send(
                Roadmap(Mapping(Refreshed(call, request.workspace, Err(why)))),
              )
            },
          )
        },
        failure: why => {
          send(Roadmap(Mapping(Refreshed(call, request.workspace, Err(why)))))
        },
      })
    MappingChoices(call, request) =>
      self.calls.push({
        route: @app.wire_name("list_counterpart_choices"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(Roadmap(Mapping(Offered(call, Ok(v))))),
            why => send(Roadmap(Mapping(Offered(call, Err(why))))),
          )
        },
        failure: why => send(Roadmap(Mapping(Offered(call, Err(why))))),
      })
    PreviewMapping(call, request) =>
      self.calls.push({
        route: @app.wire_name("preview_milestone_mapping"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(Roadmap(Mapping(Previewed(call, Ok(v))))),
            why => send(Roadmap(Mapping(Previewed(call, Err(why))))),
          )
        },
        failure: why => send(Roadmap(Mapping(Previewed(call, Err(why))))),
      })
    CreateGitHubMilestone(call, request) =>
      self.calls.push({
        route: @app.wire_name("create_github_milestone"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(Roadmap(Mapping(CreationReply(call, Ok(v))))),
            why => send(Roadmap(Mapping(CreationReply(call, Err(why))))),
          )
        },
        failure: why => send(Roadmap(Mapping(CreationReply(call, Err(why))))),
      })
    SaveMapping(call, request) =>
      self.calls.push({
        route: @app.wire_name("save_milestone_mapping"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(Roadmap(Mapping(Saved(call, Ok(v))))), why => {
            send(Roadmap(Mapping(Saved(call, Err(why)))))
          })
        },
        failure: why => send(Roadmap(Mapping(Saved(call, Err(why))))),
      })
    ReadMilestoneWork(call, request) =>
      self.calls.push({
        route: @app.wire_name("read_milestone_work"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(Roadmap(WorkListed(call, Ok(v)))), msg => {
            send(Roadmap(WorkListed(call, Err(msg))))
          })
        },
        failure: msg => send(Roadmap(WorkListed(call, Err(msg)))),
      })
    ChangeMilestoneWork(call, request) =>
      self.calls.push({
        route: @app.wire_name("change_milestone_work"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(Roadmap(LinksChanged(call, Ok(v)))), msg => {
            send(Roadmap(LinksChanged(call, Err(msg))))
          })
        },
        failure: msg => send(Roadmap(LinksChanged(call, Err(msg)))),
      })
    RecordMilestoneResult(call, request) =>
      self.calls.push({
        route: @app.wire_name("record_milestone_result"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(Roadmap(ResultRecorded(call, Ok(v)))), msg => {
            send(Roadmap(ResultRecorded(call, Err(msg))))
          })
        },
        failure: msg => send(Roadmap(ResultRecorded(call, Err(msg)))),
      })
    CheckLedgerRecords(_, _) => ()
    PreviewLedgerRepair(call, request) =>
      self.calls.push({
        route: @app.wire_name("preview_ledger_repair"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(LedgerRepair(PreviewLoaded(call, Ok(v)))),
            msg => send(LedgerRepair(PreviewLoaded(call, Err(msg)))),
          )
        },
        failure: msg => send(LedgerRepair(PreviewLoaded(call, Err(msg)))),
      })
    ConfirmLedgerRepair(call, request) =>
      self.calls.push({
        route: @app.wire_name("confirm_ledger_repair"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(LedgerRepair(ConfirmReplied(call, Ok(v)))),
            msg => send(LedgerRepair(ConfirmReplied(call, Err(msg)))),
          )
        },
        failure: msg => send(LedgerRepair(ConfirmReplied(call, Err(msg)))),
      })
    UndoLedgerRepair(call, request) =>
      self.calls.push({
        route: @app.wire_name("undo_ledger_repair"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(LedgerRepair(UndoReplied(call, Ok(v)))),
            msg => send(LedgerRepair(UndoReplied(call, Err(msg)))),
          )
        },
        failure: msg => send(LedgerRepair(UndoReplied(call, Err(msg)))),
      })
    PrepareRepairRecordsPrompt(call, project, workspace, request) =>
      self.calls.push({
        route: @app.wire_name("prepare_repair_records_prompt"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => {
              send(
                LedgerRepair(AgentPromptLoaded(call, project, workspace, Ok(v))),
              )
            },
            msg => {
              send(
                LedgerRepair(
                  AgentPromptLoaded(call, project, workspace, Err(msg)),
                ),
              )
            },
          )
        },
        failure: msg => {
          send(
            LedgerRepair(AgentPromptLoaded(call, project, workspace, Err(msg))),
          )
        },
      })
    ApplyRepairSuggestion(call, request) =>
      self.calls.push({
        route: @app.wire_name("apply_repair_suggestion"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(LedgerRepair(SuggestionApplied(call, Ok(v)))),
            msg => send(LedgerRepair(SuggestionApplied(call, Err(msg)))),
          )
        },
        failure: msg => send(LedgerRepair(SuggestionApplied(call, Err(msg)))),
      })
    ReadInfo =>
      self.calls.push({
        route: @app.wire_name("app_info"),
        request: "{}",
        success: raw => decode_or_fail(raw, v => send(InfoRead(v)), failed),
        failure: failed,
      })
    ReadProfiles =>
      self.calls.push({
        route: @app.wire_name("list_profiles"),
        request: "{}",
        success: raw => {
          decode_or_fail(raw, v => send(ProfilesListed(v)), msg => {
            send(ProfilesFailed(msg))
          })
        },
        failure: msg => send(ProfilesFailed(msg)),
      })
    ReadRuns(project) =>
      self.calls.push({
        route: @app.wire_name("list_tracked_runs"),
        request: project.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(TrackedListed(project, v)), failed)
        },
        failure: msg => send(RunsFailed(project, msg)),
      })
    ReadRepositoryRuns(project) =>
      self.calls.push({
        route: @app.wire_name("list_runs"),
        request: project.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(RunsListed(project, v)), msg => {
            send(RunsFailed(project, msg))
          })
        },
        failure: msg => send(RunsFailed(project, msg)),
      })
    // Supply the empty instance at once. Tests of setup also exercise delayed replies.
    GuidedSetup(epoch, { action: Status, .. }) =>
      send(
        SetupChanged(
          Loaded(
            epoch,
            Status,
            Ok({
              data: @app.SetupData::empty(),
              first_use: false,
              verified: None,
              creation: None,
              workspace: None,
              project: None,
              discovery: "",
              overviews: [],
              catalog: [],
              repo_setup: None,
              factory_preview: None,
              associations: @app.AssociationCatalog::empty(),
              notice: None,
            }),
          ),
        ),
      )
    ClaudeSettingsCall(epoch, req) =>
      self.calls.push({
        route: @app.wire_name("claude_preferences"),
        request: ToJson::to_json(req).stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ClaudePreference(Reply(epoch, Ok(v)))),
            failed,
          )
        },
        failure: msg => send(ClaudePreference(Reply(epoch, Err(msg)))),
      })
    PlanIssue(_, { action: List, .. }) => ()
    PlanIssue(epoch, req) =>
      self.calls.push({
        route: @app.wire_name("issue_plan"),
        request: ToJson::to_json(req).stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(IssuePlan(Reply(epoch, req.target, Ok(v)))),
            failed,
          )
        },
        failure: msg => send(IssuePlan(Reply(epoch, req.target, Err(msg)))),
      })
    AssistSetup(epoch, req) =>
      self.calls.push({
        route: @app.wire_name("setup_assist"),
        request: ToJson::to_json(req).stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            offer => send(SetupChanged(Assist(Reply(epoch, Ok(offer))))),
            failed,
          )
        },
        failure: msg => send(SetupChanged(Assist(Reply(epoch, Err(msg))))),
      })
    RepositorySetup(epoch, req) =>
      self.calls.push({
        route: @app.wire_name("repository_setup"),
        request: ToJson::to_json(req).stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(RepositoryChanged(Reply(epoch, Ok(v)))),
            failed,
          )
        },
        failure: msg => send(RepositoryChanged(Reply(epoch, Err(msg)))),
      })
    GuidedSetup(epoch, req) =>
      self.calls.push({
        route: @app.wire_name("guided_setup"),
        request: ToJson::to_json(req).stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(SetupChanged(Loaded(epoch, req.action, Ok(v)))),
            failed,
          )
        },
        failure: msg => send(SetupChanged(Loaded(epoch, req.action, Err(msg)))),
      })
    ReadProjects =>
      self.calls.push({
        route: @app.wire_name("list_projects"),
        request: "{}",
        success: raw => {
          decode_or_fail(
            raw,
            (projects : Array[@app.Project]) => {
              send(ProjectsListed(ReadOnlyArray::from_array(projects)))
            },
            failed,
          )
        },
        failure: failed,
      })
    ReadWorkspaces(project) =>
      self.calls.push({
        route: @app.wire_name("list_workspaces"),
        request: project.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspacesListed(project, v)), msg => {
            send(WorkspacesFailed(project, msg))
          })
        },
        failure: msg => send(WorkspacesFailed(project, msg)),
      })
    ReadWorkspaceSources(ws_ref) =>
      self.calls.push({
        route: @app.wire_name("list_workspace_sources"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(SourcesListed(ws_ref.workspace, v)), msg => {
            send(SourcesFailed(ws_ref.workspace, msg))
          })
        },
        failure: msg => send(SourcesFailed(ws_ref.workspace, msg)),
      })
    ReadWorkspaceIntent(ws_ref) =>
      self.calls.push({
        route: @app.wire_name("list_workspace_intent"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(IntentListed(ws_ref.workspace, v)), msg => {
            send(IntentFailed(ws_ref.workspace, msg))
          })
        },
        failure: msg => send(IntentFailed(ws_ref.workspace, msg)),
      })
    ReadWorkspaceDictionary(ws_ref) =>
      self.calls.push({
        route: @app.wire_name("list_workspace_dictionary"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(DictionaryListed(ws_ref.workspace, v)),
            msg => send(DictionaryFailed(ws_ref.workspace, msg)),
          )
        },
        failure: msg => send(DictionaryFailed(ws_ref.workspace, msg)),
      })
    ReadWorkspaceKnowledge(ws_ref) =>
      self.calls.push({
        route: @app.wire_name("list_workspace_knowledge"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(KnowledgeListed(ws_ref.workspace, v)), msg => {
            send(KnowledgeFailed(ws_ref.workspace, msg))
          })
        },
        failure: msg => send(KnowledgeFailed(ws_ref.workspace, msg)),
      })
    ReadWorkspaceProducts(ws_ref) =>
      self.calls.push({
        route: @app.wire_name("list_products"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(ProductsListed(ws_ref.workspace, v)), msg => {
            send(ProductsFailed(ws_ref.workspace, msg))
          })
        },
        failure: msg => send(ProductsFailed(ws_ref.workspace, msg)),
      })
    ReadWorkspaceWork(ws_ref, seq) =>
      self.calls.push({
        route: @app.wire_name("list_workspace_work"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkListed(ws_ref.project, seq, v)), msg => {
            send(WorkFailed(ws_ref.project, seq, msg))
          })
        },
        failure: msg => send(WorkFailed(ws_ref.project, seq, msg)),
      })
    ReadWorkspaceReviews(ws_ref, seq) =>
      self.calls.push({
        route: @app.wire_name("list_workspace_reviews"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ReviewsListed(ws_ref.project, seq, v)),
            msg => send(ReviewsFailed(ws_ref.project, seq, msg)),
          )
        },
        failure: msg => send(ReviewsFailed(ws_ref.project, seq, msg)),
      })
    ReadWorkspaceDecision(ws_ref, seq) =>
      self.calls.push({
        route: @app.wire_name("read_workspace_decision"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(DecisionLoaded(ws_ref.workspace, seq, v)),
            msg => send(DecisionFailed(ws_ref.workspace, seq, msg)),
          )
        },
        failure: msg => send(DecisionFailed(ws_ref.workspace, seq, msg)),
      })
    SubmitReviewResponse(op_id, target, req) =>
      self.calls.push({
        route: @app.wire_name("submit_review_response"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ReviewResponseReplied(op_id, target, v)),
            msg => send(ReviewResponseFailed(op_id, target, msg)),
          )
        },
        failure: msg => send(ReviewResponseFailed(op_id, target, msg)),
      })
    PreviewProductDraft(seq, req) =>
      self.calls.push({
        route: @app.wire_name("preview_product_draft"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ProductPreviewReplied(req.workspace.workspace, seq, v)),
            msg => send(ProductPreviewFailed(req.workspace.workspace, seq, msg)),
          )
        },
        failure: msg => {
          send(ProductPreviewFailed(req.workspace.workspace, seq, msg))
        },
      })
    PreviewProductAssistSubset(seq, req) =>
      self.calls.push({
        route: @app.wire_name("preview_product_draft"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => {
              send(
                ProductAssistSubsetPreviewReplied(
                  req.workspace.workspace,
                  seq,
                  v,
                ),
              )
            },
            msg => {
              send(
                ProductAssistSubsetPreviewFailed(
                  req.workspace.workspace,
                  seq,
                  msg,
                ),
              )
            },
          )
        },
        failure: msg => {
          send(
            ProductAssistSubsetPreviewFailed(req.workspace.workspace, seq, msg),
          )
        },
      })
    ListFormAssistProviders(gen, req) =>
      self.calls.push({
        route: @app.wire_name("list_agent_providers"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            (ps : Array[@app.AgentProviderStatus]) => {
              send(
                FormAssistProvidersLoaded(gen, ReadOnlyArray::from_array(ps)),
              )
            },
            msg => send(FormAssistProvidersFailed(gen, msg)),
          )
        },
        failure: msg => send(FormAssistProvidersFailed(gen, msg)),
      })
    SaveProductResource(req) =>
      self.calls.push({
        route: @app.wire_name("save_product_resource"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ProductMutationReplied(req.workspace.workspace, v)),
            msg => send(ProductMutationFailed(req.workspace.workspace, msg)),
          )
        },
        failure: msg => {
          send(ProductMutationFailed(req.workspace.workspace, msg))
        },
      })
    ArchiveProductResource(req) =>
      self.calls.push({
        route: @app.wire_name("archive_product_resource"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ProductMutationReplied(req.workspace.workspace, v)),
            msg => send(ProductMutationFailed(req.workspace.workspace, msg)),
          )
        },
        failure: msg => {
          send(ProductMutationFailed(req.workspace.workspace, msg))
        },
      })
    RestoreProductResource(req) =>
      self.calls.push({
        route: @app.wire_name("restore_product_resource"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ProductMutationReplied(req.workspace.workspace, v)),
            msg => send(ProductMutationFailed(req.workspace.workspace, msg)),
          )
        },
        failure: msg => {
          send(ProductMutationFailed(req.workspace.workspace, msg))
        },
      })
    BinProductResource(req) =>
      self.calls.push({
        route: @app.wire_name("bin_product_resource"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ProductMutationReplied(req.workspace.workspace, v)),
            msg => send(ProductMutationFailed(req.workspace.workspace, msg)),
          )
        },
        failure: msg => {
          send(ProductMutationFailed(req.workspace.workspace, msg))
        },
      })
    PurgeProductTrash(req) =>
      self.calls.push({
        route: @app.wire_name("purge_product_trash"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ProductMutationReplied(req.workspace.workspace, v)),
            msg => send(ProductMutationFailed(req.workspace.workspace, msg)),
          )
        },
        failure: msg => {
          send(ProductMutationFailed(req.workspace.workspace, msg))
        },
      })
    CreateDictionaryConcept(req) =>
      self.calls.push({
        route: @app.wire_name("add_dictionary_concept"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => {
              send(LiveConceptAdded(req.workspace.workspace, req.pref_label, v))
            },
            msg => send(LiveConceptAddFailed(msg)),
          )
        },
        failure: msg => send(LiveConceptAddFailed(msg)),
      })
    EvaluateWorkspaceSdlc(ws_ref) =>
      self.calls.push({
        route: @app.wire_name("evaluate_workspace_sdlc"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(SdlcEvaluated(ws_ref.workspace, v)), msg => {
            send(SdlcDecodeFailed(ws_ref.workspace, EvaluateWorkspaceSdlc, msg))
          })
        },
        failure: msg => send(SdlcFailed(ws_ref.workspace, msg)),
      })
    ReadWorkspaceProblems(ws_ref, generation) =>
      self.calls.push({
        route: @app.wire_name("list_workspace_problems"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ProblemsLoaded(ws_ref.workspace, generation, v)),
            msg => send(ProblemsFailed(ws_ref.workspace, generation, msg)),
          )
        },
        failure: msg => send(ProblemsFailed(ws_ref.workspace, generation, msg)),
      })
    PersistWorkspaceWorkflow(req) =>
      self.calls.push({
        route: @app.wire_name("save_workspace_workflow"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(SdlcEvaluated(req.workspace.workspace, v)),
            msg => {
              send(
                SdlcDecodeFailed(
                  req.workspace.workspace,
                  SaveWorkspaceWorkflow,
                  msg,
                ),
              )
            },
          )
        },
        failure: msg => send(SdlcFailed(req.workspace.workspace, msg)),
      })
    Add(path) => {
      let req : @app.AddProject = { path, title: None, caption: None, }
      self.calls.push({
        route: @app.wire_name("add_project"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(ProjectAdded(path~, v)), msg => {
            send(AddFailed(path~, msg))
          })
        },
        failure: msg => send(AddFailed(path~, msg)),
      })
    }
    RecordOpen(id) =>
      self.calls.push({
        route: @app.wire_name("open_project"),
        request: id.to_json().stringify(),
        success: _ => (),
        failure: failed,
      })
    RecordOpenWorkspace(ws_ref) =>
      self.calls.push({
        route: @app.wire_name("open_workspace"),
        request: ws_ref.to_json().stringify(),
        success: _ => (),
        failure: failed,
      })
    Remove(id) =>
      self.calls.push({
        route: @app.wire_name("remove_project"),
        request: id.to_json().stringify(),
        success: _ => send(ProjectRemoved(id)),
        failure: msg => send(RemoveFailed(id, msg)),
      })
    ReadDiagnostics =>
      self.calls.push({
        route: @app.wire_name("list_diagnostics"),
        request: "{}",
        success: raw => {
          decode_or_fail(raw, v => send(DiagnosticsLoaded(v)), msg => {
            send(DiagnosticsFailed(msg))
          })
        },
        failure: msg => send(DiagnosticsFailed(msg)),
      })
    ReadProcesses(epoch) =>
      self.calls.push({
        route: @app.wire_name("list_process_activity"),
        request: "{}",
        success: raw => {
          decode_or_fail(raw, v => send(ProcessesRead(epoch, Some(v))), _ => {
            send(ProcessesRead(epoch, None))
          })
        },
        failure: _ => send(ProcessesRead(epoch, None)),
      })
    ReadActivity =>
      self.calls.push({
        route: @app.wire_name("list_activity"),
        request: "{}",
        success: raw => {
          decode_or_fail(raw, v => send(ActivityLoaded(v)), msg => {
            send(ActivityFailed(msg))
          })
        },
        failure: msg => send(ActivityFailed(msg)),
      })
    StopInstance(name) =>
      self.calls.push({
        route: @app.wire_name("stop_instance"),
        request: @app.StopInstanceRequest::{ instance: name, }
        .to_json()
        .stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(InstanceStopped(v)), msg => {
            send(InstanceStopFailed(name, msg))
          })
        },
        failure: msg => send(InstanceStopFailed(name, msg)),
      })
    LaunchInstanceLink(name) =>
      self.calls.push({
        route: @app.wire_name("instance_launch_link"),
        request: @app.LaunchInstanceLinkRequest::{ instance: name, }
        .to_json()
        .stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(InstanceLaunchLinkReady(v)), msg => {
            send(InstanceLaunchFailed(name, msg))
          })
        },
        failure: msg => send(InstanceLaunchFailed(name, msg)),
      })
    BindCheckout(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("bind_workspace"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspaceMutated(req_id, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    BindBranch(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("bind_existing_branch"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspaceMutated(req_id, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    ConfirmSaved(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("confirm_workspaces"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspaceMutated(req_id, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    ForgetCheckout(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("forget_workspace"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspaceMutated(req_id, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    ReadChoices(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("read_workspace_choices"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(ChoicesRead(req_id, req.project, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    CreateWorkspace(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("create_workspace"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspaceMutated(req_id, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    RenameWorkspace(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("rename_workspace"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspaceMutated(req_id, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    ResetWorkspace(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("reset_workspace"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspaceMutated(req_id, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    DeleteWorkspace(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("delete_workspace"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(WorkspaceMutated(req_id, v)), msg => {
            send(WorkspaceMutationFailed(req_id, msg))
          })
        },
        failure: msg => send(WorkspaceMutationFailed(req_id, msg)),
      })
    ReadUiConfig(req) =>
      self.calls.push({
        route: @app.wire_name("get_ui_config"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(UiConfigLoaded(v)), msg => {
            send(UiConfigFailed(msg))
          })
        },
        failure: msg => send(UiConfigFailed(msg)),
      })
    SaveUiConfig(req) =>
      self.calls.push({
        route: @app.wire_name("save_ui_config"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(UiConfigSaved(req.scope, v)), msg => {
            send(UiConfigSaveFailed(msg))
          })
        },
        failure: msg => send(UiConfigSaveFailed(msg)),
      })
    ReadConfigFiles(req) =>
      self.calls.push({
        route: @app.wire_name("list_config_files"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(ConfigFilesLoaded(req.workspace, v)), msg => {
            send(ConfigFilesFailed(req.workspace, msg))
          })
        },
        failure: msg => send(ConfigFilesFailed(req.workspace, msg)),
      })
    SaveConfigFile(req) =>
      self.calls.push({
        route: @app.wire_name("save_config_file"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(ConfigFileSaved(req.workspace, req.scope, req.content, v)),
            msg => send(ConfigFileSaveFailed(req.workspace, msg)),
          )
        },
        failure: msg => send(ConfigFileSaveFailed(req.workspace, msg)),
      })
    ReadWorkspaceComments(ws_ref) =>
      self.calls.push({
        route: @app.wire_name("list_workspace_comments"),
        request: ws_ref.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(CommentsListed(ws_ref.workspace, v)), msg => {
            send(CommentsFailed(ws_ref.workspace, msg))
          })
        },
        failure: msg => send(CommentsFailed(ws_ref.workspace, msg)),
      })
    ReadReviewFiles(generation, req) => {
      let fail_read = msg => send(ReviewFilesRead(generation, Err(msg)))
      self.calls.push({
        route: @app.read_review_files.name(),
        request: @json.to_json(req).stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            files => send(ReviewFilesRead(generation, Ok(files))),
            fail_read,
          )
        },
        failure: fail_read,
      })
    }
    ReadWorkspaceSource(req) => {
      let request : @app.ReadDocumentText = {
        workspace: req.workspace,
        path: req.path,
      }
      let failed = reason => send(WorkspaceSourceRead(req, Err(reason)))
      self.calls.push({
        route: @app.wire_name("read_workspace_source"),
        request: request.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            (v : @app.DocumentText) => {
              send(WorkspaceSourceRead(req, Ok(v.text)))
            },
            failed,
          )
        },
        failure: failed,
      })
    }
    ReadDocumentText(req) => {
      let key : CommentDocKey = {
        workspace: req.workspace.workspace,
        path: req.path,
      }
      self.calls.push({
        route: @app.wire_name("read_document_text"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(DocumentTextRead(key, v)), msg => {
            send(DocumentTextFailed(key, msg))
          })
        },
        failure: msg => send(DocumentTextFailed(key, msg)),
      })
    }
    ReadResourceView(req) => {
      let key : CommentDocKey = {
        workspace: req.workspace.workspace,
        path: req.path,
      }
      self.calls.push({
        route: @app.wire_name("read_resource_view"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(ResourceViewRead(key, v)), msg => {
            send(ResourceViewDecodeFailed(key, msg))
          })
        },
        failure: msg => send(ResourceViewFailed(key, msg)),
      })
    }
    ReadScorecard(req) =>
      self.calls.push({
        route: @app.wire_name("read_scorecard"),
        request: req.to_json().stringify(),
        success: raw => {
          match req.target {
            Document(path~) => {
              let key : CommentDocKey = {
                workspace: req.workspace.workspace,
                path,
              }
              decode_or_fail(raw, v => send(ScorecardRead(key, v)), msg => {
                send(ScorecardDecodeFailed(key, msg))
              })
            }
            Item(item_id~) =>
              decode_or_fail(
                raw,
                v => {
                  send(ItemScorecardRead(req.workspace.workspace, item_id, v))
                },
                msg => {
                  send(
                    ItemScorecardDecodeFailed(
                      req.workspace.workspace,
                      item_id,
                      msg,
                    ),
                  )
                },
              )
            Workspace => ()
          }
        },
        failure: msg => {
          match req.target {
            Document(path~) =>
              send(
                ScorecardFailed(
                  { workspace: req.workspace.workspace, path, },
                  msg,
                ),
              )
            Item(item_id~) =>
              send(ItemScorecardFailed(req.workspace.workspace, item_id, msg))
            Workspace => ()
          }
        },
      })
    ReadRulePlan(ws_ref, scope, generation) => {
      let req : @app.ReadRulePlan = { workspace: ws_ref, scope, }
      self.calls.push({
        route: @app.wire_name("read_rule_plan"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(RulePlanRead(ws_ref.workspace, scope, generation, v)),
            msg => {
              send(
                RulePlanDecodeFailed(ws_ref.workspace, scope, generation, msg),
              )
            },
          )
        },
        failure: msg => {
          send(RulePlanFailed(ws_ref.workspace, scope, generation, msg))
        },
      })
    }
    ReadRuleDefinition(ws_ref, target, generation) => {
      let req : @app.ReadRuleDefinition = { workspace: ws_ref, target, }
      self.calls.push({
        route: @app.wire_name("read_rule_definition"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => {
              send(RuleDefinitionRead(ws_ref.workspace, target, generation, v))
            },
            msg => {
              send(
                RuleDefinitionDecodeFailed(
                  ws_ref.workspace,
                  target,
                  generation,
                  msg,
                ),
              )
            },
          )
        },
        failure: msg => {
          send(RuleDefinitionFailed(ws_ref.workspace, target, generation, msg))
        },
      })
    }
    AddComment(req, write) => {
      let ws = req.workspace.workspace
      self.calls.push({
        route: @app.wire_name("add_comment"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(CommentsWritten(ws, write, v)), msg => {
            send(CommentWriteFailed(ws, write, msg))
          })
        },
        failure: msg => send(CommentWriteFailed(ws, write, msg)),
      })
    }
    SetThreadState(req) => {
      let ws = req.workspace.workspace
      self.calls.push({
        route: @app.wire_name("set_thread_state"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            v => send(CommentsWritten(ws, ThreadStateWrite, v)),
            msg => send(CommentWriteFailed(ws, ThreadStateWrite, msg)),
          )
        },
        failure: msg => send(CommentWriteFailed(ws, ThreadStateWrite, msg)),
      })
    }
    AttachResource(req) => {
      let ws = req.workspace.workspace
      self.calls.push({
        route: @app.wire_name("attach_resource"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(CommentsWritten(ws, AttachWrite, v)), msg => {
            send(CommentWriteFailed(ws, AttachWrite, msg))
          })
        },
        failure: msg => send(CommentWriteFailed(ws, AttachWrite, msg)),
      })
    }
    ConvertNotesLog(req) => {
      let ws = req.workspace
      self.calls.push({
        route: @app.wire_name("convert_notes_log"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(CommentsWritten(ws, ConvertWrite, v)), msg => {
            send(CommentWriteFailed(ws, ConvertWrite, msg))
          })
        },
        failure: msg => send(CommentWriteFailed(ws, ConvertWrite, msg)),
      })
    }
    ListAgentProviders(gen, req) =>
      self.calls.push({
        route: @app.wire_name("list_agent_providers"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            (v : Array[@app.AgentProviderStatus]) => {
              send(
                AgentCatalogReply(
                  gen,
                  AgentProvidersLoaded(ReadOnlyArray::from_array(v)),
                ),
              )
            },
            msg => send(AgentCatalogReply(gen, AgentProvidersFailed(msg))),
          )
        },
        failure: msg => send(AgentCatalogReply(gen, AgentProvidersFailed(msg))),
      })
    ListAgentActions(gen, req) =>
      self.calls.push({
        route: @app.wire_name("list_agent_actions"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            (v : Array[@app.AgentActionDescriptorDto]) => {
              send(
                AgentCatalogReply(
                  gen,
                  AgentActionsLoaded(ReadOnlyArray::from_array(v)),
                ),
              )
            },
            msg => send(AgentCatalogReply(gen, AgentActionsFailed(msg))),
          )
        },
        failure: msg => send(AgentCatalogReply(gen, AgentActionsFailed(msg))),
      })
    ListAgentSessions(gen, req) =>
      self.calls.push({
        route: @app.wire_name("list_agent_sessions"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(
            raw,
            (v : Array[@app.AgentSessionSummaryDto]) => {
              send(
                AgentCatalogReply(
                  gen,
                  AgentSessionsLoaded(ReadOnlyArray::from_array(v)),
                ),
              )
            },
            msg => send(AgentCatalogReply(gen, AgentSessionsFailed(msg))),
          )
        },
        failure: msg => send(AgentCatalogReply(gen, AgentSessionsFailed(msg))),
      })
    ReadAgentSession(sid, gen, req) =>
      self.calls.push({
        route: @app.wire_name("read_agent_session"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(AgentSessionRead(sid, gen, v)), msg => {
            send(AgentSessionReadFailed(sid, gen, msg))
          })
        },
        failure: msg => send(AgentSessionReadFailed(sid, gen, msg)),
      })
    StartAgentSession(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("start_agent_session"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(AgentStartSucceeded(req_id, v)), msg => {
            send(AgentStartFailed(req_id, Transport(msg)))
          })
        },
        failure: msg => send(AgentStartFailed(req_id, RemoteRefusal(msg))),
      })
    SendAgentTurn(req_id, req) =>
      self.calls.push({
        route: @app.wire_name("send_agent_turn"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(AgentTurnSucceeded(req_id, v)), msg => {
            send(AgentTurnFailed(req_id, Transport(msg)))
          })
        },
        failure: msg => send(AgentTurnFailed(req_id, RemoteRefusal(msg))),
      })
    CancelAgentSession(req) =>
      self.calls.push({
        route: @app.wire_name("cancel_agent_session"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(AgentCancelSucceeded(v)), msg => {
            send(AgentCancelFailed(msg))
          })
        },
        failure: msg => send(AgentCancelFailed(msg)),
      })
    ApplyAgentProposal(req) =>
      self.calls.push({
        route: @app.wire_name("apply_agent_proposal"),
        request: req.to_json().stringify(),
        success: raw => {
          decode_or_fail(raw, v => send(AgentProposalApplied(v)), msg => {
            send(AgentProposalApplyFailed(msg))
          })
        },
        failure: msg => send(AgentProposalApplyFailed(msg)),
      })
    Stop =>
      self.calls.push({
        route: @app.wire_name("stop_app"),
        request: "{}",
        success: _ => send(AppStopping),
        failure: failed,
      })
  }
}

///|
fn TestApp::record_choose_folder(self : TestApp, send : (Msg) -> Unit) -> Unit {
  self.calls.push({
    route: @app.wire_name("choose_folder"),
    request: "{}",
    success: raw => {
      decode_or_fail(raw, v => send(FolderChosen(v)), msg => {
        send(BrowseFailed(msg))
      })
    },
    failure: msg => send(BrowseFailed(msg)),
  })
}

///|
/// A view with its server. Each message and each call that it causes is complete
/// when a function of the view returns.
priv struct TestView {
  app : TestApp
  mut model : Model
  /// What the model asked of the page, and not of the server.
  page : Array[Effect]
}

///|
fn TestView::TestView(
  surface~ : @app.Surface = Browser,
  instance~ : @app.InstanceName = @app.InstanceName::of_channel(Stable),
  primary_sidebar~ : PrimarySidebar = Shown,
  window~ : WindowSize = Wide,
  chosen_profile~ : @app.ProfileId? = None,
  strip~ : StripItem = Intent,
) -> TestView {
  let model = Model::Model(
    surface~,
    instance~,
    primary_sidebar~,
    window~,
    chosen_profile~,
  )
  // Most tests are about the projects, so the view starts on `Intent`, as after
  // a user selected it. A test of Home gives `strip=Home`, the first page.
  let model = if strip == model.strip {
    model
  } else {
    {
      ..model,
      strip,
      history: NavHistory(
        NavTarget(
          route=NoRoute,
          strip~,
          perspective=Plan,
          plan_view=Board,
          review_doc=Spec,
        ),
      ),
    }
  }
  { app: { calls: [], }, model, page: [], }
}

///|
fn TestView::send(self : TestView, msg : Msg) -> Unit {
  let (model, effects) = step(self.model, msg)
  self.model = model
  for effect in effects {
    match effect {
      Call(call) => self.app.record_call(call, msg => self.send(msg))
      // The desktop app is also in memory, and the routes have different names.
      ChooseFolder => self.app.record_choose_folder(msg => self.send(msg))
      effect => self.page.push(effect)
    }
  }
}

///|
/// The oldest call of the command that has no answer.
fn TestView::take(self : TestView, command : String) -> TestCall raise {
  let index = self.app.calls.search_by(call => {
    call.route == @app.wire_name(command)
  })
  guard index is Some(index) else { fail("the view did not call \{command}") }
  self.app.calls.remove(index)
}

///|
fn[T : ToJson] TestView::reply(
  self : TestView,
  command : String,
  value : T,
) -> Unit raise {
  (self.take(command).success)(value.to_json().stringify())
}

///|
/// The server refuses the oldest call of the command, with a text for the user.
fn TestView::refuse(
  self : TestView,
  command : String,
  text : String,
) -> Unit raise {
  (self.take(command).failure)(text)
}

///|
fn TestView::lose(self : TestView, command : String) -> Unit raise {
  (self.take(command).failure)(
    "No answer from Mission Control: the connection to Mission Control ended before the reply",
  )
}

///|
/// The names of the calls that have no answer.
fn TestView::waiting(self : TestView) -> Array[String] {
  self.app.calls.map(call => call.route)
}

///|
/// What the view asked of the page since the last look.
fn TestView::take_page(self : TestView) -> Array[Effect] {
  let effects = self.page.copy()
  self.page.clear()
  effects
}

///|
fn id(value : Int32) -> @app.ProjectId raise {
  let suffix = value.to_string().pad_start(8, '0')
  @app.ProjectId::ProjectId("urn:mc:proj:p-\{suffix}")
}

///|
fn ws_id(value : Int32) -> @app.WorkspaceId raise {
  let suffix = value.to_string().pad_start(8, '0')
  @app.WorkspaceId::WorkspaceId("urn:mc:ws:w-\{suffix}")
}

///|
fn project(
  value : Int32,
  path : String,
  folder~ : @app.FolderState = Present,
) -> @app.Project raise {
  let name = path.split("/").last().unwrap().to_owned()
  let title_text = if name.is_empty() { path } else { name }
  {
    id: id(value),
    title: @app.ProjectTitle(title_text),
    caption: None,
    name,
    demo: false,
    registration: None,
    parent: None,
    backend: @app.BackendId::folder(),
    path,
    folder,
    added: @app.UnixMillis::UnixMillis(0),
    opened: None,
  }
}

///|
fn sample_workspace(
  value : Int32,
  name : String,
  path : String,
  branch? : String,
) -> @app.Workspace raise {
  let position : @app.Position = match branch {
    Some(line) =>
      OnLine(
        line=@app.LineName(line),
        revision=@app.RevisionId("1111111111111111111111111111111111111111"),
      )
    None => Unversioned
  }
  {
    id: ws_id(value),
    name: @app.WorkspaceName(name),
    path,
    backend: match branch {
      Some(_) => @app.BackendId::git()
      None => @app.BackendId::folder()
    },
    folder: Present,
    position,
    opened: None,
  }
}

///|
fn info(instance~ : String = "stable") -> @app.AppInfo raise {
  {
    instance: @app.InstanceName::InstanceName(instance),
    version: @contracts.Version::Version("0.5.0"),
    workflow_contract_version: Some(@app.workflow_contract_version),
  }
}

///|
fn default_ui_config() -> @app.WorkspaceUiConfig {
  {
    nav_panel: LeftNav,
    panels: @app.PanelDockConfig::default(),
    dictionary: @app.DictionaryDisplayConfig::default(),
    source_kind: Default,
    source_origin: None,
    dictionary_source_kind: Default,
    dictionary_source_origin: None,
    scopes: [],
    problems: [],
  }
}

///|
/// A connected view with the projects `research` (1) and `docs` (2). The page did
/// nothing yet and the server has no call to answer.
fn connected_view(surface~ : @app.Surface = Browser) -> TestView raise {
  let view = TestView(surface~)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  view.reply("list_projects", [
    project(1, "/code/research"),
    project(2, "/work/docs"),
  ])
  view.reply("get_ui_config", default_ui_config())
  view.reply("list_profiles", profiles())
  view.take_page() |> ignore
  view
}

///|
test "a view reads the instance and the projects after each connection" {
  let view = TestView()
  assert_eq(view.model.connection, Connecting)
  view.send(ConnectionChanged(Connecting))
  assert_eq(view.waiting(), [])
  assert_true(view.model.projects is None)
  view.send(ConnectionChanged(Connected))
  assert_eq(view.waiting(), [
    "app:app_info", "app:list_projects", "app:get_ui_config", "app:list_profiles",
  ])
  view.reply("app_info", info(instance="nightly"))
  view.reply("list_projects", [project(1, "/code/research")])
  view.reply("get_ui_config", default_ui_config())
  view.reply("list_profiles", profiles())
  assert_eq(view.model.info, Some(info(instance="nightly")))
  assert_eq(view.model.projects, Some([project(1, "/code/research")]))
  // The server does not repeat the events that the view missed.
  view.send(ConnectionChanged(Reconnecting))
  assert_eq(view.model.projects, Some([project(1, "/code/research")]))
  assert_eq(view.waiting(), [])
  view.send(ConnectionChanged(Connected))
  assert_eq(view.waiting(), [
    "app:app_info", "app:list_projects", "app:get_ui_config",
  ])
}

///|
test "a view has the name of its instance before it connects, if it is not stable" {
  let nightly = TestView(instance=@app.InstanceName("nightly"))
  assert_eq(nightly.model.other_instance(), Some("nightly"))
  assert_eq(TestView().model.other_instance(), None)
}

///|
test "a new list replaces the list" {
  let view = connected_view()
  view.send(ProjectsListed([project(3, "/code/new")]))
  assert_eq(view.model.projects, Some([project(3, "/code/new")]))
}

///|
test "an open project is in the address, and the server records the time" {
  let view = connected_view()
  view.send(ActionChosen(OpenProject(project(2, "/work/docs"))))
  assert_eq(view.model.open_project(), Some(project(2, "/work/docs")))
  assert_eq(view.take_page(), [PushHash(ProjectRoute(id(2)))])
  assert_eq(view.take("open_project").request, "\"urn:mc:proj:p-00000002\"")
  assert_eq(view.take("list_workspaces").request, "\"urn:mc:proj:p-00000002\"")
  // The browser reports the new address.
  view.send(HashChanged(ProjectRoute(id(2))))
  view.send(ActionChosen(OpenProject(project(2, "/work/docs"))))
  assert_eq(view.take_page(), [])
  assert_eq(view.waiting(), [])
}

///|
test "the address of the page opens a project" {
  let view = TestView()
  view.send(HashChanged(ProjectRoute(id(2))))
  assert_true(view.model.open_project() is None)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  view.reply("list_projects", [project(2, "/work/docs")])
  view.reply("get_ui_config", default_ui_config())
  view.reply("list_profiles", profiles())
  assert_eq(view.model.open_project(), Some(project(2, "/work/docs")))
  // The program that gave the link did the open_project record; list_workspaces loads live workspaces.
  assert_eq(view.waiting(), ["app:list_workspaces"])
  ignore(view.take("list_workspaces"))
  // The user goes back in the history of the browser, and forward.
  // The main area then has no button to remove a project.
  view.send(HashChanged(NoRoute))
  assert_true(view.model.open_id() is None)
  view.send(HashChanged(ProjectRoute(id(2))))
  assert_eq(view.waiting(), ["app:open_project"])
  assert_eq(view.take_page(), [KeepFocus])
}

///|
test "a project that is not in the list is no open project and no failure" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(99))))
  assert_true(view.model.open_project() is None)
  assert_eq(view.waiting(), [])
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  view.reply("open_project", project(1, "/code/research"))
  view.send(ProjectsListed([project(2, "/work/docs")]))
  assert_true(view.model.open_project() is None)
  assert_eq(view.model.open_id(), Some(id(1)))
  assert_true(view.model.notice is None)
}

///|
test "a project opens with no connection, and nothing is recorded" {
  let view = connected_view()
  view.send(ConnectionChanged(Reconnecting))
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  assert_eq(view.model.open_project(), Some(project(1, "/code/research")))
  assert_eq(view.waiting(), [])
}

///|
test "only a view of the same kind shows the project of a program" {
  let rows : Array[(@app.Surface, @app.ProjectId?)] = [
    (Browser, None),
    (Desktop, Some(id(2))),
  ]
  for row in rows {
    let (surface, expected) = row
    let view = connected_view(surface~)
    view.send(ProjectShown({ project: id(2), surface: Desktop, }))
    assert_eq(view.model.open_id(), expected)
    assert_eq(
      view.take_page(),
      match expected {
        None => []
        Some(pid) => [PushHash(ProjectRoute(pid))]
      },
    )
    assert_eq(
      view.waiting(),
      if expected is None {
        []
      } else {
        ["app:list_workspaces"]
      },
    )
  }
}

///|
test "a refused path keeps the text and shows the message of the server" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  assert_eq(view.take_page(), [ShowDialog(AddElement)])
  view.send(PathTyped("/code/reserch"))
  view.send(AddSubmitted)
  assert_eq(view.model.dialog, AddDialog(path="/code/reserch", state=Sending))
  // A second click, or text that the browser sends late, changes nothing.
  view.send(AddSubmitted)
  view.send(PathTyped("/code/r"))
  assert_eq(view.waiting(), ["app:add_project"])
  view.refuse("add_project", "The folder /code/reserch does not exist.")
  assert_eq(
    view.model.dialog,
    AddDialog(
      path="/code/reserch",
      state=Refused("The folder /code/reserch does not exist."),
    ),
  )
  // The button has the focus, if the user sent the path with it.
  assert_eq(view.take_page(), [FocusPath])
  view.send(PathTyped("/code/research"))
  assert_eq(view.model.dialog, AddDialog(path="/code/research", state=Typing))
}

///|
test "a path with no text is not sent" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  view.send(AddSubmitted)
  view.send(PathTyped("  "))
  view.send(AddSubmitted)
  assert_eq(view.waiting(), [])
  assert_eq(view.model.dialog, AddDialog(path="  ", state=Typing))
}

///|
test "a path is not sent with no connection" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/code/new"))
  view.send(ConnectionChanged(Reconnecting))
  view.send(AddSubmitted)
  assert_eq(view.waiting(), [])
  assert_eq(view.model.dialog, AddDialog(path="/code/new", state=Typing))
}

///|
test "an added project opens, and the dialog closes" {
  let view = connected_view()
  let added = project(3, "/code/new")
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/code/new"))
  view.send(AddSubmitted)
  view.take_page() |> ignore
  let reply : @app.AddedProject = {
    project: added,
    addition: New,
    target: RepositoryOnly,
  }
  let call = view.take("add_project")
  assert_eq(call.request, "{\"path\":\"/code/new\"}")
  (call.success)(reply.to_json().stringify())
  assert_eq(view.model.dialog, NoDialog)
  // The button that opened the dialog can be gone: the empty page had it.
  assert_eq(view.take_page(), [
    HideDialog(AddElement),
    KeepFocus,
    PushHash(ProjectRoute(id(3))),
  ])
  // The event with the new list can come after the reply.
  assert_eq(view.model.open_project(), Some(added))
  assert_eq(view.waiting(), ["app:open_project", "app:list_workspaces"])
}

///|
test "a path that the list has opens that project" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/work/docs/"))
  view.send(AddSubmitted)
  let reply : @app.AddedProject = {
    project: project(2, "/work/docs", folder=Missing),
    addition: AlreadyListed,
    target: RepositoryOnly,
  }
  view.reply("add_project", reply)
  assert_eq(
    view.model.projects,
    Some([
      project(1, "/code/research"),
      project(2, "/work/docs", folder=Missing),
    ]),
  )
  assert_eq(view.model.open_id(), Some(id(2)))
}

///|
test "an answer for a closed dialog changes nothing" {
  let reply : @app.AddedProject = {
    project: project(3, "/code/new"),
    addition: New,
    target: RepositoryOnly,
  }
  let answers : Array[(TestView) -> Unit raise] = [
    view => view.reply("add_project", reply),
    view => view.refuse("add_project", "The folder is not there."),
  ]
  for answer in answers {
    let view = connected_view()
    view.send(ActionChosen(AddProject))
    view.send(PathTyped("/code/new"))
    view.send(AddSubmitted)
    view.send(CloseDialog)
    assert_eq(view.model.dialog, NoDialog)
    view.send(ActionChosen(AddProject))
    view.send(PathTyped("/other"))
    let before = view.model
    answer(view)
    assert_eq(view.model, before)
  }
}

///|
test "a lost connection keeps the text of the path" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/code/new"))
  view.send(AddSubmitted)
  view.send(ConnectionChanged(Reconnecting))
  view.lose("add_project")
  guard view.model.dialog is AddDialog(path~, state=Refused(error)) else {
    fail("the dialog is \{@debug.to_string(view.model.dialog)}")
  }
  assert_eq(path, "/code/new")
  assert_true(error.contains("the connection to Mission Control ended"))
}

///|
/// A desktop view that shows the dialog with this text of the user and waits for the
/// folder dialog of the system.
fn browsing_view(text : String) -> TestView raise {
  let view = connected_view(surface=Desktop)
  view.send(ActionChosen(AddProject))
  view.send(PathTyped(text))
  view.take_page() |> ignore
  view.send(BrowseChosen)
  assert_eq(view.waiting(), ["app:choose_folder"])
  assert_eq(view.model.dialog, AddDialog(path=text, state=Browsing))
  view
}

///|
test "a folder that the user selects in a window is the path" {
  let view = browsing_view("/old")
  // The user cannot open a second folder dialog, change the text or send it.
  view.send(BrowseChosen)
  view.send(PathTyped("/other"))
  view.send(AddSubmitted)
  assert_eq(view.waiting(), ["app:choose_folder"])
  let chosen : @app.ChosenFolder = { path: Some("/code/docs"), }
  view.reply("choose_folder", chosen)
  assert_eq(view.model.dialog, AddDialog(path="/code/docs", state=Typing))
  assert_eq(view.take_page(), [FocusPath])
  // The user decides when the server gets the path.
  assert_eq(view.waiting(), [])
  view.send(AddSubmitted)
  assert_eq(view.waiting(), ["app:add_project"])
}

///|
test "a folder dialog that the user cancels keeps the text" {
  let view = browsing_view("/code/rese")
  let cancelled : @app.ChosenFolder = { path: None, }
  view.reply("choose_folder", cancelled)
  assert_eq(view.model.dialog, AddDialog(path="/code/rese", state=Typing))
  assert_eq(view.take_page(), [FocusPath])
}

///|
test "a folder dialog that does not open gives the reason and keeps the text" {
  let view = browsing_view("/code/rese")
  view.refuse("choose_folder", "The window is closed.")
  assert_eq(
    view.model.dialog,
    AddDialog(path="/code/rese", state=Refused("The window is closed.")),
  )
  assert_eq(view.take_page(), [FocusPath])
  // The user can try it again.
  view.send(BrowseChosen)
  assert_eq(view.waiting(), ["app:choose_folder"])
}

///|
test "a folder for a closed dialog changes nothing" {
  let view = browsing_view("")
  view.send(CloseDialog)
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/new"))
  view.take_page() |> ignore
  let chosen : @app.ChosenFolder = { path: Some("/code/docs"), }
  view.reply("choose_folder", chosen)
  assert_eq(view.model.dialog, AddDialog(path="/new", state=Typing))
  assert_eq(view.take_page(), [])
}

///|
test "a browser view does not ask for a folder dialog" {
  let view = connected_view(surface=Browser)
  view.send(ActionChosen(AddProject))
  view.send(BrowseChosen)
  assert_eq(view.waiting(), [])
  assert_eq(view.model.dialog, Dialog::add())
}

///|
test "one dialog is open at a time" {
  let view = connected_view()
  view.send(ActionChosen(StopApp))
  // The dialog is over each control.
  view.send(ActionChosen(AddProject))
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  assert_true(view.model.open_id() is None)
  assert_eq(view.model.dialog, ConfirmStop)
  assert_eq(view.take_page(), [ShowDialog(StopElement)])
  view.send(CloseDialog)
  // The browser also reports the end of the dialog.
  view.send(DialogClosed(StopElement))
  assert_eq(view.model.dialog, NoDialog)
  // The control that had the focus before the dialog can be gone.
  assert_eq(view.take_page(), [HideDialog(StopElement), KeepFocus])
  assert_eq(view.waiting(), [])
}

///|
test "a removed project leaves the list and the address" {
  let view = connected_view()
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  view.reply("open_project", project(1, "/code/research"))
  view.take_page() |> ignore
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  assert_eq(view.model.open_id(), Some(id(1)))
  let call = view.take("remove_project")
  assert_eq(call.request, "\"urn:mc:proj:p-00000001\"")
  (call.success)(project(1, "/code/research").to_json().stringify())
  assert_eq(view.model.projects, Some([project(2, "/work/docs")]))
  assert_true(view.model.open_id() is None)
  assert_eq(view.take_page(), [ReplaceHash(NoRoute), KeepFocus])
}

///|
test "the focus stays in the page when a control of the list goes away" {
  let view = connected_view()
  let both = view.model.projects.unwrap()
  // The time of a project changed, or a program added one.
  view.send(ProjectsListed(both))
  view.send(
    ProjectsListed(ReadOnlyArray::from_array([..both, project(3, "/code/new")])),
  )
  assert_eq(view.take_page(), [])
  view.send(ProjectsListed(both))
  assert_eq(view.take_page(), [KeepFocus])
  view.send(ProjectsListed([]))
  assert_eq(view.take_page(), [KeepFocus])
  // The empty page had a button.
  view.send(ProjectsListed([]))
  assert_eq(view.take_page(), [])
  view.send(ProjectsListed(both))
  assert_eq(view.take_page(), [KeepFocus])
}

///|
test "the focus stays in the page when a different project opens" {
  // Each project has its own button that removes it.
  let shown = connected_view()
  let address = connected_view()
  for view in [shown, address] {
    view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
    assert_eq(view.take_page(), [PushHash(ProjectRoute(id(1)))])
  }
  shown.send(ProjectShown({ project: id(2), surface: Browser, }))
  assert_eq(shown.take_page(), [PushHash(ProjectRoute(id(2))), KeepFocus])
  address.send(HashChanged(ProjectRoute(id(2))))
  assert_eq(address.take_page(), [KeepFocus])
}

///|
test "the focus stays in the page when the rows have a new order" {
  let view = connected_view()
  let research = project(1, "/code/research")
  let docs = project(2, "/work/docs")
  view.send(ProjectsListed([docs, research]))
  assert_eq(view.take_page(), [KeepFocus])
  view.send(ProjectsListed([docs, research, project(3, "/code/new")]))
  assert_eq(view.take_page(), [])
}

///|
test "a second request to remove a project shows no failure" {
  let view = connected_view()
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  view.reply("remove_project", project(1, "/code/research"))
  view.refuse("remove_project", "No project has the ID 1.")
  assert_true(view.model.notice is None)
}

///|
test "a refused call shows the message of the server until the user closes it" {
  let view = connected_view()
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  view.refuse("remove_project", "The project list is not saved.")
  assert_eq(view.model.notice, Some("The project list is not saved."))
  assert_eq(view.model.projects.unwrap().length(), 2)
  view.send(NoticeDismissed)
  assert_true(view.model.notice is None)
  assert_eq(view.take_page(), [KeepFocus])
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  view.refuse("open_project", "The project list is not saved.")
  assert_eq(view.model.notice, Some("The project list is not saved."))
  // A dialog can give the focus back to the button that closes the message.
  view.send(ActionChosen(StopApp))
  view.send(CloseDialog)
  assert_true(view.model.notice is Some(_))
  // The next command of the user starts with no old message.
  view.take_page() |> ignore
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  assert_true(view.model.notice is None)
  assert_eq(view.take_page(), [KeepFocus])
}

///|
test "the next stop or the next project starts with no old message" {
  let view = connected_view()
  view.send(CallFailed("Old"))
  view.send(ActionChosen(StopApp))
  view.send(StopConfirmed)
  assert_true(view.model.notice is None)
  view.refuse("stop_app", "Not now.")
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/code/new"))
  view.send(AddSubmitted)
  let reply : @app.AddedProject = {
    project: project(3, "/code/new"),
    addition: New,
    target: RepositoryOnly,
  }
  view.reply("add_project", reply)
  assert_true(view.model.notice is None)
}

///|
test "a call that a lost connection ends shows no message" {
  // The status bar shows the loss.
  let view = connected_view()
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  view.send(ConnectionChanged(Reconnecting))
  view.lose("remove_project")
  assert_true(view.model.notice is None)
}

///|
test "a confirmed stop stops Mission Control" {
  let view = connected_view()
  // Only the dialog can confirm.
  view.send(StopConfirmed)
  assert_eq(view.waiting(), [])
  view.send(ActionChosen(StopApp))
  view.send(StopConfirmed)
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.waiting(), ["app:stop_app"])
  view.take_page() |> ignore
  view.reply("stop_app", @app.Stopping::{ })
  assert_eq(view.model.connection, Stopped)
  assert_eq(view.take_page(), [EndConnection, KeepFocus])
  // The event comes also.
  view.send(AppStopping)
  assert_eq(view.take_page(), [])
}

///|
test "a stop is not sent with no connection" {
  let view = connected_view()
  view.send(ActionChosen(StopApp))
  view.send(ConnectionChanged(Reconnecting))
  view.send(StopConfirmed)
  assert_eq(view.waiting(), [])
  assert_eq(view.model.dialog, ConfirmStop)
}

///|
test "the stop of the server is not a failure of the stop call" {
  let view = connected_view()
  view.send(ActionChosen(StopApp))
  view.send(StopConfirmed)
  view.send(AppStopping)
  assert_eq(view.model.connection, Stopped)
  view.lose("stop_app")
  assert_true(view.model.notice is None)
}

///|
test "a refused stop shows the message" {
  let view = connected_view()
  view.send(ActionChosen(StopApp))
  view.send(StopConfirmed)
  view.refuse("stop_app", "Not now.")
  assert_eq(view.model.connection, Connected)
  assert_eq(view.model.notice, Some("Not now."))
}

///|
test "a view that ended closes its dialog and does not change" {
  // Only the connection knows of a restart, and it ended before it told the view.
  let closed : Array[Effect] = [HideDialog(AddElement), KeepFocus]
  let ends : Array[(Msg, ConnectionState, Array[Effect])] = [
    (AppStopping, Stopped, [EndConnection, ..closed]),
    (ConnectionChanged(Stopped), Stopped, closed),
    (ConnectionChanged(Restarted), Restarted, closed),
  ]
  for row in ends {
    let (msg, state, effects) = row
    let view = connected_view()
    view.send(ActionChosen(AddProject))
    view.take_page() |> ignore
    view.send(msg)
    assert_eq(view.model.connection, state)
    assert_eq(view.model.dialog, NoDialog)
    assert_eq(view.take_page(), effects)
    let ended = view.model
    view.send(ConnectionChanged(Reconnecting))
    view.send(ConnectionChanged(Connected))
    view.send(ActionChosen(StopApp))
    view.send(AppStopping)
    assert_eq(view.model, ended)
    assert_eq(view.take_page(), [])
    assert_eq(view.waiting(), [])
  }
}

///|
test "a page that cannot connect shows the reason" {
  let view = TestView()
  view.send(ConnectionFailed("the URL is not correct"))
  assert_eq(view.model.notice, Some("the URL is not correct"))
}

///|
test "data that the view does not know gives a message and keeps the list" {
  let view = connected_view()
  view.send(ConnectionChanged(Connected))
  view.reply("list_projects", "no list")
  assert_eq(view.model.projects.unwrap().length(), 2)
  assert_true(
    view.model.notice is Some(text) &&
    text.has_prefix("Mission Control sent data"),
  )
}

///|
test "the user hides and shows the primary sidebar, and the browser keeps it" {
  let view = TestView()
  assert_eq(view.model.primary_sidebar, Shown)
  for state in [PrimarySidebar::Hidden, Shown] {
    view.send(ActionChosen(SetPrimarySidebar(state)))
    assert_eq(view.model.primary_sidebar, state)
    assert_eq(view.take_page(), [
      StorePrimarySidebar(state),
      FocusPrimarySidebarControl(state),
    ])
    // A second click before the page changes.
    view.send(ActionChosen(SetPrimarySidebar(state)))
    assert_eq(view.model.primary_sidebar, state)
    assert_eq(view.take_page(), [])
  }
  assert_eq(view.waiting(), [])
}

///|
test "the user collapses and expands the project header, and the browser keeps it" {
  let view = connected_view()
  // With no open project, the main area has no project header.
  assert_false(view.model.can_change_project_header())
  assert_false(SetProjectHeader(HeaderCollapsed).enabled(view.model))
  view.send(ActionChosen(SetProjectHeader(HeaderCollapsed)))
  assert_eq(view.model.project_header, HeaderExpanded)
  view.send(HashChanged(ProjectRoute(id(1))))
  view.take_page() |> ignore
  assert_eq(view.model.shown_project_header(), HeaderExpanded)
  for state in [ProjectHeader::HeaderCollapsed, HeaderExpanded] {
    view.send(ActionChosen(SetProjectHeader(state)))
    assert_eq(view.model.project_header, state)
    assert_eq(view.model.shown_project_header(), state)
    assert_eq(view.take_page(), [
      StoreProjectHeader(state),
      FocusProjectHeaderControl,
    ])
    // A second click before the page changes.
    view.send(ActionChosen(SetProjectHeader(state)))
    assert_eq(view.model.project_header, state)
    assert_eq(view.take_page(), [])
  }
}

///|
test "the action for the project header gives the state that the user does not see" {
  let view = connected_view()
  let found = () => {
    actions(view.model).filter(action => action.id() == ProjectHeaderId)
  }
  assert_eq(found(), [])
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_eq(found(), [SetProjectHeader(HeaderCollapsed)])
  assert_eq(found()[0].title(), "Collapse project header")
  view.send(ActionChosen(SetProjectHeader(HeaderCollapsed)))
  assert_eq(found(), [SetProjectHeader(HeaderExpanded)])
  assert_eq(found()[0].title(), "Expand project header")
}

///|
test "a project with a missing folder keeps the project header expanded" {
  let view = TestView()
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  view.reply("list_projects", [
    project(1, "/code/research"),
    project(2, "/work/docs", folder=Missing),
  ])
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(ActionChosen(SetProjectHeader(HeaderCollapsed)))
  assert_eq(view.model.shown_project_header(), HeaderCollapsed)
  // The header of the other project has the warning and the control that removes it.
  view.send(HashChanged(ProjectRoute(id(2))))
  assert_eq(view.model.project_header, HeaderCollapsed)
  assert_eq(view.model.shown_project_header(), HeaderExpanded)
  assert_false(view.model.can_change_project_header())
  assert_true(
    actions(view.model).iter().all(action => action.id() != ProjectHeaderId),
  )
  view.take_page() |> ignore
  view.send(ActionChosen(SetProjectHeader(HeaderExpanded)))
  assert_eq(view.model.project_header, HeaderCollapsed)
  assert_eq(view.take_page(), [])
  // The choice of the user is there again for a project with a folder.
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_eq(view.model.shown_project_header(), HeaderCollapsed)
}

///|
test "a view starts with the project header that the browser kept" {
  let model = Model::Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    project_header=HeaderCollapsed,
    window=Wide,
  )
  assert_eq(model.project_header, HeaderCollapsed)
  assert_eq(TestView().model.project_header, HeaderExpanded)
}

///|
test "the text of the browser for the project header" {
  for state in [ProjectHeader::HeaderExpanded, HeaderCollapsed] {
    assert_eq(ProjectHeader::of_stored(state.stored()), state)
    assert_eq(state.other().other(), state)
    assert_not_eq(state.other(), state)
  }
  assert_eq(ProjectHeader::of_stored("collapsed"), HeaderCollapsed)
  for
    text in [
      "", "expanded", "Collapsed", " collapsed", "collapsed ", "hidden", "true",
      "{}",
    ] {
    assert_eq(ProjectHeader::of_stored(text), HeaderExpanded)
  }
}

///|
test "a view starts with the state that the browser kept" {
  assert_eq(
    TestView(primary_sidebar=Hidden).model.primary_sidebar,
    PrimarySidebar::Hidden,
  )
}

///|
test "a small window keeps the state of the primary sidebar for a wide one" {
  let view = TestView(primary_sidebar=Hidden)
  view.send(WindowResized(Small))
  // The page can be older than the window.
  view.send(ActionChosen(SetPrimarySidebar(Shown)))
  assert_eq(view.model.primary_sidebar, PrimarySidebar::Hidden)
  assert_eq(view.take_page(), [])
  view.send(WindowResized(Wide))
  assert_eq(view.model.primary_sidebar, PrimarySidebar::Hidden)
  view.send(ActionChosen(SetPrimarySidebar(Shown)))
  assert_eq(view.model.primary_sidebar, PrimarySidebar::Shown)
}

///|
test "the text of the browser for the primary sidebar" {
  for state in [PrimarySidebar::Shown, Hidden] {
    assert_eq(PrimarySidebar::of_stored(state.stored()), state)
  }
  assert_eq(PrimarySidebar::of_stored("hidden"), Hidden)
  for text in ["", "shown", "Hidden", " hidden", "hidden ", "true", "{}"] {
    assert_eq(PrimarySidebar::of_stored(text), Shown)
  }
}

///|
test "typed URN hash route parsing and formatting" {
  let pid = id(3)
  let wid = ws_id(7)
  assert_eq(parse_route("#/projects/urn:mc:proj:p-00000003"), ProjectRoute(pid))
  assert_eq(
    parse_route("#/projects/urn%3Amc%3Aproj%3Ap-00000003"),
    ProjectRoute(pid),
  )
  assert_eq(
    parse_route(
      "#/projects/urn:mc:proj:p-00000003/workspaces/urn:mc:ws:w-00000007",
    ),
    WorkspaceRoute(pid, wid),
  )
  assert_eq(
    parse_route(
      "#/projects/urn%3Amc%3Aproj%3Ap-00000003/workspaces/urn%3Amc%3Aws%3Aw-00000007",
    ),
    WorkspaceRoute(pid, wid),
  )
  for
    text in [
      "", "#", "#/", "#/x", "#/projects", "#/projects/", "#/projects/3", "#/projects/urn:mc:proj:p-00000003/x",
      "#/projects/urn:mc:proj:p-00000003/workspaces/", "#/projects/urn:mc:proj:p-00000003/workspaces/bad",
      "/projects/urn:mc:proj:p-00000003",
    ] {
    assert_eq(parse_route(text), NoRoute, msg=text)
  }
  assert_eq(
    Route::ProjectRoute(pid).to_hash(),
    "#/projects/urn:mc:proj:p-00000003",
  )
  assert_eq(
    Route::WorkspaceRoute(pid, wid).to_hash(),
    "#/projects/urn:mc:proj:p-00000003/workspaces/urn:mc:ws:w-00000007",
  )
  assert_eq(parse_route(Route::NoRoute.to_hash()), NoRoute)
}

///|
test "live workspace switching, missing workspace hash fallback, and empty/unavailable states" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(
    2,
    "billing",
    "/worktrees/billing",
    branch="feat/billing",
  )
  let set = @app.WorkspaceSet([w1, w2], default_id=w1.id)
  // Hash names a missing workspace -> falls back to default and replaces hash.
  view.send(HashChanged(WorkspaceRoute(p1.id, ws_id(99))))
  view.reply("open_project", p1)
  view.take_page() |> ignore
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(set))
  assert_eq(view.model.active_workspace_id(), Some(w1.id))
  assert_eq(view.take_page(), [ReplaceHash(WorkspaceRoute(p1.id, w1.id))])
  assert_true(view.model.has_perspectives())
  // Switching to peer workspace updates hash and calls open_workspace and the visible Intent reads.
  view.send(ActionChosen(OpenWorkspace(p1, w2)))
  assert_eq(view.model.active_workspace_id(), Some(w2.id))
  assert_eq(view.take_page(), [PushHash(WorkspaceRoute(p1.id, w2.id))])
  assert_eq(view.waiting(), [
    "app:list_workspace_intent", "app:get_ui_config", "app:open_workspace", "app:list_workspace_intent",
    "app:get_ui_config",
  ])
  // Empty workspace hides perspectives and clears workspace hash.
  view.send(WorkspacesChanged({ project: p1.id, workspaces: Empty, }))
  assert_false(view.model.has_perspectives())
  assert_eq(view.model.active_workspace_id(), None)
  assert_eq(view.take_page(), [ReplaceHash(ProjectRoute(p1.id))])
  // Unavailable workspace also hides perspectives.
  view.send(
    WorkspacesChanged({
      project: p1.id,
      workspaces: Unavailable(reason=StoreMissing, remembered=[]),
    }),
  )
  assert_false(view.model.has_perspectives())
}

///|
test "HashChanged to a workspace route collapses immediately when Empty or Unavailable is cached" {
  let view = connected_view()
  let p1 = project(1, "/code/bare.git")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply("list_workspaces", @app.ProjectWorkspaces::Empty)
  view.take_page() |> ignore
  view.send(HashChanged(WorkspaceRoute(p1.id, ws_id(77))))
  assert_eq(view.model.open_place, ProjectRoute(p1.id))
  assert_eq(view.model.active_workspace_id(), None)
  assert_eq(view.take_page(), [ReplaceHash(ProjectRoute(p1.id))])
  view.send(
    WorkspacesChanged({
      project: p1.id,
      workspaces: Unavailable(reason=StoreMissing, remembered=[]),
    }),
  )
  view.take_page() |> ignore
  view.send(HashChanged(WorkspaceRoute(p1.id, ws_id(88))))
  assert_eq(view.model.open_place, ProjectRoute(p1.id))
  assert_eq(view.take_page(), [ReplaceHash(ProjectRoute(p1.id))])
}

///|
test "reconnecting refreshes workspaces in the background while keeping Ready visible" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let set = @app.WorkspaceSet([w1], default_id=w1.id)
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(set))
  assert_eq(view.waiting(), ["app:list_workspace_intent", "app:get_ui_config"])
  view.send(ConnectionChanged(Reconnecting))
  view.send(ConnectionChanged(Connected))
  // Cached Ready workspaces remain visible while ReadWorkspaces refreshes in background.
  assert_eq(view.model.open_workspaces(), Some(Ready(Populated(set))))
  assert_true(view.waiting().contains("app:list_workspaces"))
}

///|
test "missing active worktree renders cleanly and exposes Missing active folder" {
  let view = connected_view()
  let p1 = project(1, "/code/payments")
  let missing_ws : @app.Workspace = {
    ..sample_workspace(
      2,
      "billing",
      "/worktrees/billing",
      branch="feat/billing",
    ),
    folder: Missing,
  }
  let set = @app.WorkspaceSet([missing_ws], default_id=missing_ws.id)
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(set))
  assert_eq(
    view.model.active_workspace_value().map(w => w.folder),
    Some(Missing),
  )
}

///|
test "adding a checkout via the add-project dialog records open_workspace for that workspace" {
  let view = connected_view()
  let existing = project(1, "/code/research")
  let target_ws = ws_id(2)
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/worktrees/research-feat"))
  view.send(AddSubmitted)
  let reply : @app.AddedProject = {
    project: existing,
    addition: AlreadyListed,
    target: WorkspaceRoot(target_ws),
  }
  view.reply("add_project", reply)
  assert_eq(view.model.open_place, WorkspaceRoute(existing.id, target_ws))
  assert_eq(view.waiting(), ["app:open_workspace", "app:list_workspaces"])
  let call = view.take("open_workspace")
  assert_eq(
    call.request,
    "{\"project\":\"\{existing.id.to_string()}\",\"workspace\":\"\{target_ws.to_string()}\"}",
  )
}

///|
test "toggling an open multi-workspace project collapses and expands its sidebar tree and prunes removed projects" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let p2 = project(2, "/work/docs")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  assert_false(view.model.is_project_collapsed(p1.id))
  // Toggling disclosure collapses the nested workspace cards.
  view.send(ProjectTreeToggled(p1.id))
  assert_true(view.model.is_project_collapsed(p1.id))
  // Removing and re-adding the project prunes its stale collapsed state.
  view.send(ProjectsListed([p2]))
  assert_false(view.model.is_project_collapsed(p1.id))
  view.send(ProjectsListed([p1, p2]))
  assert_false(view.model.is_project_collapsed(p1.id))
  // Re-opening and toggling expands back cleanly.
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  view.send(ProjectTreeToggled(p1.id))
  assert_true(view.model.is_project_collapsed(p1.id))
  view.send(ProjectTreeToggled(p1.id))
  assert_false(view.model.is_project_collapsed(p1.id))
}

///|
test "navigating back reconciles a disappeared workspace URN to the cached default workspace" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  let p2 = project(2, "/work/docs")
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(
      @app.WorkspaceSet([w1, w2], default_id=w1.id),
    ),
  )
  // Visit w2, then switch to p2.
  view.send(ActionChosen(OpenWorkspace(p1, w2)))
  view.reply("open_workspace", w2)
  view.send(ActionChosen(OpenProject(p2)))
  view.reply("open_project", p2)
  view.reply("list_workspaces", @app.ProjectWorkspaces::Empty)
  view.take_page() |> ignore

  // w2 disappears on p1 while p2 is open.
  view.send(
    WorkspacesChanged({
      project: p1.id,
      workspaces: @app.ProjectWorkspaces::Populated(
        @app.WorkspaceSet([w1], default_id=w1.id),
      ),
    }),
  )

  // Navigating Back reconciles p1/w2 to p1/w1 and replaces the hash cleanly.
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.open_place, WorkspaceRoute(p1.id, w1.id))
  assert_eq(view.take_page(), [
    ReplaceHash(WorkspaceRoute(p1.id, w1.id)),
    KeepFocus,
  ])
  let open_call = view.take("open_workspace")
  assert_true(open_call.request.contains(w1.id.to_string()))
}

///|
test "closing the gate inspector restores focus to its trigger and Escape yields to native dialogs" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  ignore(view.take("list_workspaces"))
  view.take_page() |> ignore

  // Open and close inspector in Plan Board -> restores focus to board card trigger.
  view.send(ItemSelected(ChgMask))
  assert_true(view.model.active_mockup().inspector_open())
  assert_true(view.model.shortcut_msg(DismissOverlay) is Some(CloseInspector))
  view.send(CloseInspector)
  assert_false(view.model.active_mockup().inspector_open())
  assert_eq(view.take_page(), [Focus(WorkflowItemTrigger(Plan, Board, ChgMask))])
  // Closing when already closed emits no effect.
  view.send(CloseInspector)
  assert_eq(view.take_page(), [])

  // Open and close inspector in Build -> restores focus to pipeline row trigger.
  view.send(ActionChosen(SetPerspective(Build)))
  view.send(ItemSelected(ChgRefund))
  view.take_page() |> ignore
  view.send(CloseInspector)
  assert_eq(view.take_page(), [
    Focus(WorkflowItemTrigger(Build, Board, ChgRefund)),
  ])

  // When a native dialog is open, DismissOverlay returns None so the browser handles Escape.
  view.send(ActionChosen(AddProject))
  assert_true(view.model.shortcut_msg(DismissOverlay) is None)
  view.send(CloseDialog)
  view.take_page() |> ignore

  // Perspective tablist keyboard navigation updates perspective and focuses the active tab.
  view.send(PerspectiveTabMoved(Review))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.take_page(), [Focus(PerspectiveTab(Review))])

  // ProjectRemoved prunes collapsed_projects immediately.
  let w1 = sample_workspace(1, "main", "/code/research", branch="main")
  let w2 = sample_workspace(2, "feat", "/worktrees/feat", branch="feat/ui")
  view.send(
    WorkspacesChanged({
      project: p1.id,
      workspaces: @app.ProjectWorkspaces::Populated(
        @app.WorkspaceSet([w1, w2], default_id=w1.id),
      ),
    }),
  )
  view.send(ProjectTreeToggled(p1.id))
  assert_true(view.model.is_project_collapsed(p1.id))
  view.send(ProjectRemoved(p1.id))
  assert_false(view.model.is_project_collapsed(p1.id))
}

///|
test "brand customization and quick appearance cycling emit storage effects and validate inputs" {
  let view = connected_view()
  view.take_page() |> ignore

  // Clicking the brand emblem opens Settings directly on Appearance.
  view.send(OpenSettingsTab(Appearance))
  assert_eq(view.model.settings, Open(Appearance))
  assert_eq(view.take_page(), [FocusSettingsBack])

  // Quick appearance cycle persists Light -> Dark -> System.
  view.send(AppearanceCycled)
  assert_eq(view.model.appearance, Light)
  assert_eq(view.take_page(), [StoreAppearance(Light)])
  view.send(AppearanceCycled)
  assert_eq(view.model.appearance, Dark)
  assert_eq(view.take_page(), [StoreAppearance(Dark)])

  // Valid monogram and display title update brand and persist.
  view.send(BrandMonogramChanged("ac"))
  assert_eq(
    view.model.brand.mark,
    Monogram(BrandMonogram::parse("AC").unwrap()),
  )
  assert_eq(view.take_page(), [StoreBrand(view.model.brand)])

  view.send(BrandTitleChanged("Acme Control"))
  assert_eq(view.model.brand.title.as_str(), "Acme Control")
  assert_eq(view.take_page(), [StoreBrand(view.model.brand)])

  // Invalid custom image sets brand_error without overwriting saved brand.
  let saved = view.model.brand
  view.send(BrandImageSelected("https://evil.example/logo.png"))
  assert_eq(view.model.brand, saved)
  assert_true(view.model.brand_error is Some(_))
  assert_eq(view.take_page(), [])

  // Reset returns to Mission Control defaults and persists.
  view.send(BrandReset)
  assert_eq(view.model.brand, BrandConfig::default())
  assert_eq(view.model.brand_error, None)
  assert_eq(view.take_page(), [StoreBrand(BrandConfig::default())])
}

///|
test "Knowledge perspective navigates Dictionary and KB, adds local concepts, and links with Review" {
  let view = connected_view()
  let p1 = project(1, "/code/research")
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  ignore(view.take("list_workspaces"))

  // Jump from Review Concept Peek straight into Knowledge -> Data Dictionary.
  view.send(OpenConceptInDictionary(Pan))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.knowledge_view, Dictionary)
  assert_eq(view.model.active_mockup().active_concept(), Pan)

  // Validation rejects empty/overlong local concept submission; valid input clears query and reveals term.
  view.send(DictGraphChosen(Graph(MountedPci)))
  view.send(DictQueryChanged("Idempotency"))
  view.send(DictConceptSubmitted)
  assert_eq(view.model.dict_draft_error, Some("Enter a concept label."))
  view.send(DictDraftLabelChanged(String::make(61, 'x')))
  view.send(DictDraftDefChanged("Valid definition."))
  view.send(DictConceptSubmitted)
  assert_eq(
    view.model.dict_draft_error,
    Some("Concept label is too long (61/60 characters)."),
  )
  view.send(DictDraftLabelChanged("Chargeback Window"))
  view.send(
    DictDraftDefChanged(
      "Time window during which an issuer may dispute a capture.",
    ),
  )
  view.send(DictConceptSubmitted)
  assert_eq(view.model.dict_draft_error, None)
  assert_eq(view.model.dict_draft_label, "")
  assert_eq(view.model.dict_query, "")
  assert_eq(view.model.dict_graph, AllGraphs)
  assert_eq(
    view.model.active_mockup().active_concept(),
    LocalConcept(try! LocalConceptId(1)),
  )

  // Selecting a filtered-out concept or KB document widens filters so the target is visible.
  view.send(DictGraphChosen(Graph(LocalPayments)))
  view.send(DictQueryChanged("Chargeback"))
  view.send(ConceptSelected(Pan))
  assert_eq(view.model.dict_graph, AllGraphs)
  assert_eq(view.model.dict_query, "")

  // Switch to Knowledge Base, verify filtered jump widens source/query, and navigate Back cleanly.
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  assert_eq(view.model.knowledge_view, KnowledgeBase)
  view.send(KbSourceChosen(Source(MountedRo)))
  view.send(KbQueryChanged("Runbook"))
  view.send(KbDocChosen(KbAdrMasking))
  assert_eq(view.model.kb_source, AllKbSources)
  assert_eq(view.model.kb_query, "")
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.knowledge_view, Dictionary)

  // Jump from a Dictionary backlink into Review for the target item and doc.
  view.send(OpenBacklinkInReview(ChgRefund, Spec))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.active_mockup().selected_item(), ChgRefund)
  assert_eq(view.model.review_doc, Spec)
}

///|
test "workspace sources wait for Mounts and refresh when it reopens" {
  let view = connected_view()
  let p1 = project(1, "/code/payments")
  let w1 = sample_workspace(1, "payments", "/code/payments", branch="main")
  let w2 = sample_workspace(
    2,
    "payments-billing",
    "/worktrees/payments-billing",
    branch="feat/billing",
  )
  let set = @app.WorkspaceSet([w1, w2], default_id=w1.id)
  let sample_sources : @app.WorkspaceSources = {
    workspace: w1.id,
    sources: [
      InTree({
        id: @app.SourceId("urn:mc:src:openspec-11111111"),
        name: @app.SourceName("openspec"),
        adapter: @app.AdapterId::openspec(),
        role: Intent,
        location: Subpath(@app.TreePath("openspec")),
        path: "/code/payments/openspec",
        access: ReadWrite,
        status: Available,
      }),
      Mounted(
        Resolved({
          id: @app.SourceId("urn:mc:src:org-kb-22222222"),
          name: @app.SourceName("org-kb"),
          kind: @app.MountKind::folder(),
          role: KnowledgeBase,
          target: "/org/pci-kb",
          resolved_path: "/org/pci-kb",
          access: ReadOnly,
          trust: UserMount,
          origin: @app.ConfigOrigin(
            "/home/ada/.config/mission-control/mission-control.toml",
          ),
          status: Available,
        }),
      ),
    ],
    problems: [],
  }
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(set))
  assert_eq(view.model.active_sources_load(), Idle)
  assert_eq(view.waiting(), ["app:list_workspace_intent", "app:get_ui_config"])
  view.app.calls.clear()
  view.send(OpenSettingsTab(Mounts))
  assert_eq(view.waiting(), ["app:list_workspace_sources", "app:get_ui_config"])
  view.reply("list_workspace_sources", sample_sources)
  assert_eq(view.model.active_sources_load(), Ready(sample_sources))
  view.send(SettingsTabChosen(Workflow))
  view.app.calls.clear()
  view.send(SettingsTabChosen(Mounts))
  assert_eq(view.waiting(), ["app:list_workspace_sources", "app:get_ui_config"])
  view.refuse("list_workspace_sources", "server error")
  assert_eq(view.model.active_sources_load(), Failed("server error"))
}

///|
test "live workspace intent loads and selects live items and documents" {
  let view = connected_view()
  let p1 = project(1, "/code/payments")
  let w1 = sample_workspace(1, "main", "/code/payments", branch="main")
  let set = @app.WorkspaceSet([w1], default_id=w1.id)
  let sample_intent : @app.WorkspaceIntent = {
    workspace: w1.id,
    items: [
      {
        id: "urn:mc:intent:add-audit-11111111",
        slug: "add-audit",
        title: "Add Audit Trail",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/add-audit",
        task_progress: { completed: 1, total: 2, },
        packet: {
          documents: [
            {
              step: 1,
              role: Proposal,
              title: "Add Audit Trail",
              path: "openspec/changes/add-audit/proposal.md",
              summary: "Record audit events.",
              review: None,
              source_lines: ["# Add Audit Trail"],
              requirements: [],
              tasks: [],
            },
            {
              step: 2,
              role: Tasks,
              title: "Tasks",
              path: "openspec/changes/add-audit/tasks.md",
              summary: "1/2 tasks completed",
              review: None,
              source_lines: ["- [x] 1.1 Wire", "- [ ] 1.2 Test"],
              requirements: [],
              tasks: [
                { code: "1.1", label: "Wire", completed: true, },
                { code: "1.2", label: "Test", completed: false, },
              ],
            },
          ],
        },
      },
    ],
    specs: [
      {
        step: 1,
        role: RequirementsSpecification(Current),
        title: "Access Spec",
        path: "openspec/specs/app/access/spec.md",
        summary: "Session access",
        review: None,
        source_lines: ["# Access Spec"],
        requirements: [],
        tasks: [],
      },
      {
        step: 2,
        role: RequirementsSpecification(Current),
        title: "Launch Spec",
        path: "openspec/specs/cli/launch/spec.md",
        summary: "CLI launch",
        review: None,
        source_lines: ["# Launch Spec"],
        requirements: [],
        tasks: [],
      },
    ],
    diagnostics: [],
  }
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(set))
  assert_eq(view.model.active_intent_load(), Loading)
  view.reply("list_workspace_intent", sample_intent)
  assert_eq(view.model.active_live_intent(), Some(sample_intent))
  assert_false(view.model.resolves_current_specs_review(sample_intent))
  view.send(LiveIntentSelected("urn:mc:intent:add-audit-11111111"))
  view.send(LiveDocSelected(1))
  assert_eq(view.model.selected_live_doc, 1)
  assert_eq(view.model.live_review_target, ActiveChangePacket)
  // Opening a current specification card from Plan targets CurrentSpecifications even when active changes exist.
  view.send(LiveSpecOpened(1))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.live_review_target, CurrentSpecifications)
  assert_eq(view.model.selected_live_doc, 1)
  assert_true(view.model.resolves_current_specs_review(sample_intent))
  // Selecting an active change returns Review to the change reading packet.
  view.send(LiveIntentSelected("urn:mc:intent:add-audit-11111111"))
  assert_eq(view.model.live_review_target, ActiveChangePacket)
  assert_eq(view.model.selected_live_doc, 0)
  assert_false(view.model.resolves_current_specs_review(sample_intent))
}

///|
test "terminal connection transitions clear any open diagram overlay" {
  let view = connected_view()
  let ov : DiagramOverlay = {
    id: "diagram-1",
    kind: @diagrams.Mermaid,
    source: "graph TD\n  A --> B",
    zoom: Fit,
  }
  view.send(DiagramOverlayOpened(ov))
  assert_eq(view.model.diagram_overlay, Some(ov))
  view.send(ConnectionChanged(Restarted))
  assert_eq(view.model.diagram_overlay, None)
}

///|
test "the user selects a panel of the secondary sidebar, and the browser keeps it" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  view.take_page() |> ignore
  // The user made no choice at the start.
  assert_eq(view.model.secondary_sidebar, SecondaryByPerspective)
  assert_eq(view.model.secondary_panel, PerspectivePanel)
  // A tab of the project panel. The sidebar is then open for each perspective.
  view.send(SecondaryPanelChosen(ProjectPanel))
  assert_eq(view.model.secondary_sidebar, SecondaryShown)
  assert_eq(view.model.secondary_panel, ProjectPanel)
  assert_eq(view.take_page(), [
    StoreSecondarySidebar(SecondaryShown),
    StoreSecondaryPanel(ProjectPanel),
    FocusSecondaryPanelControl(ProjectPanel),
  ])
  // The same panel again changes nothing in the browser.
  view.send(SecondaryPanelChosen(ProjectPanel))
  assert_eq(view.take_page(), [FocusSecondaryPanelControl(ProjectPanel)])
  // The control of the top bar closes the sidebar, keeps the panel, and keeps the focus.
  view.send(SecondarySidebarSet(SecondaryHidden))
  assert_eq(view.model.secondary_sidebar, SecondaryHidden)
  assert_eq(view.model.secondary_panel, ProjectPanel)
  assert_eq(view.take_page(), [
    StoreSecondarySidebar(SecondaryHidden),
    FocusSecondarySidebarControl,
  ])
  // A closed sidebar that closes again changes nothing in the browser.
  view.send(SecondarySidebarSet(SecondaryHidden))
  assert_eq(view.take_page(), [FocusSecondarySidebarControl])
  // The control of the top bar opens the sidebar, and does not change the panel.
  view.send(SecondarySidebarSet(SecondaryShown))
  assert_eq(view.model.secondary_sidebar, SecondaryShown)
  assert_eq(view.model.secondary_panel, ProjectPanel)
  assert_eq(view.take_page(), [
    StoreSecondarySidebar(SecondaryShown),
    FocusSecondarySidebarControl,
  ])
  // A tab of the open sidebar changes only the panel.
  view.send(SecondaryPanelChosen(PerspectivePanel))
  assert_eq(view.model.secondary_sidebar, SecondaryShown)
  assert_eq(view.model.secondary_panel, PerspectivePanel)
  assert_eq(view.take_page(), [
    StoreSecondaryPanel(PerspectivePanel),
    FocusSecondaryPanelControl(PerspectivePanel),
  ])
}

///|
test "a view starts with the panel of the secondary sidebar that the browser kept" {
  let model = Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    secondary_panel=ProjectPanel,
    window=Wide,
  )
  assert_eq(model.secondary_panel, ProjectPanel)
  assert_eq(model.secondary_sidebar, SecondaryByPerspective)
}

///|
test "main-canvas config editor opens outside Settings, preserves drafts, and applies saved [ui.panels]" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  view.reply("open_project", project(1, "/code/research"))
  let ws_id = @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main"),
    path: "/code/research",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([ws], default_id=ws_id)),
  )
  // Open Settings first, then open Project Config Editor via command action.
  view.send(ActionChosen(OpenSettings))
  assert_true(view.model.settings is Open(_))
  view.send(ActionChosen(OpenConfigEditor(Project)))
  // Settings closes and Config Editor mounts on Main Canvas.
  assert_eq(view.model.settings, Closed)
  assert_eq(view.model.main_surface, ConfigEditorSurface(Project))
  assert_eq(view.model.config_editor_scope, Project)
  let v_after_open = view.model.config_editor_version
  // Typing edits draft without bumping config_editor_version.
  view.send(ConfigEditorEdited("[ui.panels]\nnavigation = \"secondary\"\n"))
  assert_eq(view.model.config_editor_version, v_after_open)
  assert_true(view.model.config_editor_is_dirty(Project))
  // Switching perspective returns to PerspectiveSurface while preserving draft.
  view.send(ActionChosen(SetPerspective(Review)))
  assert_eq(view.model.main_surface, PerspectiveSurface)
  assert_true(view.model.config_editor_is_dirty(Project))
  // Reopening User scope preserves Project draft and switches scope cleanly.
  view.send(ActionChosen(OpenConfigEditor(User)))
  assert_eq(view.model.main_surface, ConfigEditorSurface(User))
  assert_true(view.model.config_editor_is_dirty(Project))
  // Saving applies refreshed [ui.panels] immediately to panel_docks.
  let updated_ui : @app.WorkspaceUiConfig = {
    nav_panel: RightSecondary,
    panels: { navigation: Secondary, inspector: Secondary, project: Secondary, },
    dictionary: @app.DictionaryDisplayConfig::default(),
    source_kind: ProjectFile,
    source_origin: None,
    dictionary_source_kind: Default,
    dictionary_source_origin: None,
    scopes: [],
    problems: [],
  }
  let submitted = view.model.config_editor_text(Project)
  view.send(
    ConfigFileSaved(view.model.active_workspace_ref(), Project, submitted, {
      entries: [],
      effective_ui: updated_ui,
    }),
  )
  assert_eq(view.model.panel_docks.navigation, Secondary)
  assert_eq(view.model.panel_docks.inspector, Secondary)
  assert_false(view.model.config_editor_is_dirty(Project))
}

///|
test "stale workspace config replies are ignored and in-flight edits survive save completion" {
  let view = connected_view()
  let active_ws = view.model.active_workspace_ref()
  let other_ws : @app.WorkspaceRef? = Some({
    project: id(2),
    workspace: try! @app.WorkspaceId("urn:mc:ws:other-99999999"),
  })
  let stale_entry : @app.ConfigFileEntry = {
    scope: Project,
    path: Some("/other/mission-control.toml"),
    format: Toml,
    exists: true,
    content: "[ui.panels]\nnavigation = \"secondary\"\n",
    writable: true,
    active_in_loader: true,
    parse_error: None,
  }
  let default_ui : @app.WorkspaceUiConfig = {
    nav_panel: LeftNav,
    panels: @app.PanelDockConfig::default(),
    dictionary: @app.DictionaryDisplayConfig::default(),
    source_kind: Default,
    source_origin: None,
    dictionary_source_kind: Default,
    dictionary_source_origin: None,
    scopes: [],
    problems: [],
  }
  view.send(ActionChosen(OpenConfigEditor(User)))
  // Stale load from a different workspace must be ignored completely.
  view.send(
    ConfigFilesLoaded(other_ws, {
      entries: [stale_entry],
      effective_ui: default_ui,
    }),
  )
  assert_false(view.model.config_files is Ready(_))

  // Load matching User entry, edit, start save, continue typing while save is pending.
  let user_entry : @app.ConfigFileEntry = {
    scope: User,
    path: Some("/home/alice/.config/mission-control/mission-control.toml"),
    format: Toml,
    exists: true,
    content: "[logging]\nlevel = \"info\"\n",
    writable: true,
    active_in_loader: true,
    parse_error: None,
  }
  view.send(
    ConfigFilesLoaded(active_ws, {
      entries: [user_entry],
      effective_ui: default_ui,
    }),
  )
  let v1 = "[logging]\nlevel = \"debug\"\n"
  view.send(ConfigEditorEdited(v1))
  view.send(SaveConfigFileRequested)
  assert_eq(view.model.config_file_save, ConfigFileSaving(User))

  // Typing while save is pending keeps ConfigFileSaving so duplicate saves are blocked.
  let v2 = "[logging]\nlevel = \"trace\"\n"
  view.send(ConfigEditorEdited(v2))
  assert_eq(view.model.config_file_save, ConfigFileSaving(User))
  let calls_before_dup = view.waiting().length()
  view.send(SaveConfigFileRequested)
  assert_eq(view.waiting().length(), calls_before_dup)

  // When the save of v1 finishes, v2 must NOT be overwritten and version must NOT bump.
  let ver_before = view.model.config_editor_version
  let saved_entry : @app.ConfigFileEntry = { ..user_entry, content: v1, }
  view.send(
    ConfigFileSaved(active_ws, User, v1, {
      entries: [saved_entry],
      effective_ui: default_ui,
    }),
  )
  assert_eq(view.model.config_editor_text(User), v2)
  assert_true(view.model.config_editor_is_dirty(User))
  assert_eq(view.model.config_editor_version, ver_before)
}

///|
test "Settings Data Dictionary saves [ui.dictionary] independently and quick toggle picks LocalProject or User" {
  let view = connected_view()
  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-00000001")
  let ws : @app.Workspace = {
    id: ws_id,
    name: try! @app.WorkspaceName("main"),
    path: "/code/research",
    backend: @app.BackendId::git(),
    folder: Present,
    position: Unversioned,
    opened: None,
  }
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(
    WorkspacesListed(
      id(1),
      Populated(try! @app.WorkspaceSet([ws], default_id=ws.id)),
    ),
  )
  assert_false(view.model.show_intrinsic_concepts())

  // Open Settings -> Data Dictionary, toggle show_intrinsic on, choose User scope, and save.
  let (m1, fx1) = step(view.model, OpenSettingsTab(Dictionary))
  assert_eq(m1.settings, Open(Dictionary))
  assert_true(fx1.iter().any(e => e is Call(ReadUiConfig(_))))
  let (m2, _) = step(m1, ShowIntrinsicConceptsToggled(true))
  assert_true(m2.show_intrinsic_concepts())
  let (m3, _) = step(m2, UiConfigScopeChosen(User))
  let (m4, fx4) = step(m3, SaveDictionaryDisplayConfig)
  assert_eq(m4.ui_config_save, UiConfigSaving(User))
  let mut saw_dict_only = false
  for fx in fx4 {
    if fx is Call(SaveUiConfig(req)) {
      assert_eq(req.scope, User)
      assert_eq(req.nav_panel, None)
      assert_eq(req.panels, None)
      assert_eq(req.dictionary, Some({ show_intrinsic: Some(true), }))
      saw_dict_only = true
    }
  }
  assert_true(saw_dict_only)

  // Quick toggle uses LocalProject when a writable local target path exists,
  // and falls back to User when LocalProject has no target_path.
  let cfg_writable : @app.WorkspaceUiConfig = {
    ..default_ui_config(),
    scopes: [
      {
        scope: LocalProject,
        target_path: Some("/code/research/mission-control.local.toml"),
        active_origin: None,
        writable: true,
        configured_nav_panel: None,
        configured_panels: None,
        configured_dictionary: None,
      },
    ],
  }
  let (m5, _) = step(view.model, UiConfigLoaded(cfg_writable))
  let (m6, fx6) = step(m5, QuickToggleIntrinsicConcepts)
  assert_true(m6.show_intrinsic_concepts())
  let mut saw_local_quick = false
  for fx in fx6 {
    if fx is Call(SaveUiConfig(req)) {
      assert_eq(req.scope, LocalProject)
      assert_eq(req.nav_panel, None)
      assert_eq(req.panels, None)
      assert_eq(req.dictionary, Some({ show_intrinsic: Some(true), }))
      saw_local_quick = true
    }
  }
  assert_true(saw_local_quick)

  let cfg_unwritable : @app.WorkspaceUiConfig = {
    ..default_ui_config(),
    scopes: [
      {
        scope: LocalProject,
        target_path: None,
        active_origin: None,
        writable: false,
        configured_nav_panel: None,
        configured_panels: None,
        configured_dictionary: None,
      },
    ],
  }
  let (m7, _) = step(view.model, UiConfigLoaded(cfg_unwritable))
  let (_, fx7) = step(m7, QuickToggleIntrinsicConcepts)
  let mut saw_user_fallback = false
  for fx in fx7 {
    if fx is Call(SaveUiConfig(req)) {
      assert_eq(req.scope, User)
      assert_eq(req.nav_panel, None)
      assert_eq(req.panels, None)
      saw_user_fallback = true
    }
  }
  assert_true(saw_user_fallback)
}

///|
test "workspace A to B to A rejects obsolete failures and successes" {
  let view = delivery_view()
  let project = project(1, "/code/research")
  let first = sample_workspace(1, "research", "/code/research", branch="main")
  let second = sample_workspace(
    2,
    "shell-home",
    "/worktrees/shell-home",
    branch="feat/shell-home",
  )
  let epoch = view.model.read_epoch
  view.send(ActionChosen(OpenWorkspace(project, second)))
  view.send(ActionChosen(OpenWorkspace(project, first)))
  assert_true(view.model.read_epoch > epoch)
  let before = view.model.intent_load(first.id)
  view.send(ScopedReply(epoch, IntentFailed(first.id, "late")))
  assert_eq(view.model.intent_load(first.id), before)
  view.send(
    ScopedReply(epoch, IntentListed(first.id, comments_intent(first.id))),
  )
  assert_eq(view.model.intent_load(first.id), before)
}

///|
test "refocus releases a hidden dictionary read and rejects the old reply" {
  let view = delivery_view()
  let w = sample_workspace(1, "research", "/code/research", branch="main")
  view.send(ActionChosen(SetKnowledgeView(Dictionary)))
  assert_true(view.model.dictionary_load(w.id) is Loading)
  let epoch = view.model.read_epoch
  view.send(ActionChosen(SelectStripItem(Intent)))
  view.send(PageVisibilityChanged(PageHidden))
  view.send(PageVisibilityChanged(PageVisible))
  assert_true(view.model.dictionary_load(w.id) is Idle)
  view.send(ActionChosen(SetKnowledgeView(Dictionary)))
  assert_true(view.model.dictionary_load(w.id) is Loading)
  view.send(ScopedReply(epoch, DictionaryFailed(w.id, "late")))
  assert_true(view.model.dictionary_load(w.id) is Loading)
}

///|
test "a reset event invalidates hidden Knowledge even when the branch and commit stay the same" {
  let view = delivery_view()
  let pid = project(1, "/code/research").id
  guard view.model.workspace_load(pid) is Some(Ready(Populated(set))) else {
    fail("Expected registered workspaces")
  }
  let w = sample_workspace(1, "research", "/code/research", branch="main")
  let old : @app.WorkspaceKnowledge = {
    workspace: w.id,
    bundles: [],
    documents: [],
    problems: [],
  }
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  view.send(KnowledgeListed(w.id, old))
  view.send(ActionChosen(SelectStripItem(Intent)))
  assert_true(view.model.knowledge_load(w.id) is Ready(_))
  let epoch = view.model.read_epoch
  let changed = set.with_registration(
    Some({ revision: "after-reset", pending: false, linked: [], }),
  )
  view.send(
    WorkspacesChanged({ project: pid, workspaces: Populated(changed), }),
  )
  view.send(ScopedReply(epoch, KnowledgeListed(w.id, old)))
  assert_true(view.model.knowledge_load(w.id) is Idle)
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  assert_true(view.model.knowledge_load(w.id) is Loading)
}

///|
test "returning to Knowledge without Intent checks for edits once and keeps the previous document until the reply" {
  let view = delivery_view()
  let p = project(1, "/code/research")
  let a = sample_workspace(
    2,
    "shell-home",
    "/worktrees/shell-home",
    branch="feat/shell-home",
  )
  let b = sample_workspace(1, "research", "/code/research", branch="main")
  view.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  view.send(ActionChosen(OpenWorkspace(p, a)))
  assert_true(view.model.intent_load(a.id) is Idle)
  let old = kb_fixture(a.id)
  view.send(KnowledgeListed(a.id, old))
  // Leave the source read pending. On return it needs one fresh request too.
  view.send(ActionChosen(OpenWorkspace(p, b)))
  let edited = {
    ..old,
    documents: [
      { ..old.documents[0], title: "Edited on disk", },
      old.documents[1],
    ],
  }
  view.app.calls.clear()
  view.send(ActionChosen(OpenWorkspace(p, a)))
  assert_eq(
    view
    .waiting()
    .filter(name => name == "app:list_workspace_knowledge")
    .length(),
    1,
  )
  assert_eq(
    view.waiting().filter(name => name == "app:list_workspace_sources").length(),
    1,
  )
  assert_eq(
    view.waiting().filter(name => name == "app:get_ui_config").length(),
    1,
  )
  assert_true(
    view.model.knowledge_load(a.id) is Ready(kb) &&
    kb.documents[0].title == "intro",
  )
  view.reply("list_workspace_knowledge", edited)
  assert_true(
    view.model.knowledge_load(a.id) is Ready(kb) &&
    kb.documents[0].title == "Edited on disk",
  )
  assert_true(view.model.intent_load(a.id) is Idle)
}

///|
test "returning to Products without Intent reloads the visible report only once" {
  let view = delivery_view()
  let p = project(1, "/code/research")
  let a = sample_workspace(
    2,
    "shell-home",
    "/worktrees/shell-home",
    branch="feat/shell-home",
  )
  let b = sample_workspace(1, "research", "/code/research", branch="main")
  view.send(ActionChosen(SelectStripItem(Products)))
  view.send(ActionChosen(OpenWorkspace(p, a)))
  view.send(ProductsListed(a.id, Available(empty_report(a.id))))
  view.send(ActionChosen(OpenWorkspace(p, b)))
  view.app.calls.clear()
  view.send(ActionChosen(OpenWorkspace(p, a)))
  assert_eq(
    view.waiting().filter(name => name == "app:list_products").length(),
    1,
  )
  assert_true(view.model.products_load(a.id) is Ready(_))
  assert_true(view.model.intent_load(a.id) is Idle)
}

///|
test "WorkspaceSourceRead scrolls only for in-range 1-based line numbers" {
  let view = delivery_view()
  let ws_ref = view.model.active_workspace_ref().unwrap()
  let two_lines = "first line\nsecond line"
  let cases : Array[(Int32?, Array[Effect])] = [
    (Some(0), []),
    (Some(-3), []),
    (Some(1), [ScrollToSourceLine(0)]),
    (Some(2), [ScrollToSourceLine(1)]),
    (Some(3), []),
    (None, []),
  ]
  for i, pair in cases {
    let (line, expected) = pair
    let req : SourceRequest = {
      workspace: ws_ref,
      path: "README.md",
      line,
      generation: i + 1,
    }
    let m0 = { ..view.model, main_surface: WorkspaceSource(req, None), }
    let (m1, fx) = step(m0, WorkspaceSourceRead(req, Ok(two_lines)))
    assert_eq(m1.main_surface, WorkspaceSource(req, Some(Ok(two_lines))))
    assert_eq(fx.iter().collect(), expected)
  }
}

///|
test "same-workspace Back clears WorkspaceSource and ResolvingDocument and drops late source replies" {
  let view = delivery_view()
  let ws_ref = view.model.active_workspace_ref().unwrap()
  // Visit Plan, then Knowledge in the same workspace so Back targets Plan.
  view.send(ActionChosen(SetPerspective(Plan)))
  view.send(ActionChosen(SetPerspective(Knowledge)))
  assert_eq(view.model.perspective, Knowledge)

  // 1. Open an unmatched finding into WorkspaceSource (read pending), press Back before reply arrives.
  let pending_req : SourceRequest = {
    workspace: ws_ref,
    path: "AGENTS.md",
    line: Some(1),
    generation: 1,
  }
  let m_loading = {
    ..view.model,
    main_surface: WorkspaceSource(pending_req, None),
  }
  let (m_back, _) = step(m_loading, ActionChosen(NavigateBack))
  assert_eq(m_back.perspective, Plan)
  assert_eq(m_back.main_surface, PerspectiveSurface)
  // Late reply for the abandoned request must be ignored.
  let (m_after_reply, reply_fx) = step(
    m_back,
    WorkspaceSourceRead(pending_req, Ok("# Agents\n")),
  )
  assert_eq(m_after_reply.main_surface, PerspectiveSurface)
  assert_eq(reply_fx.iter().collect(), [])

  // 2. Same-workspace Back also clears ResolvingDocument.
  let problem = try! @app.WireProblem(
    severity=Warning,
    source=Rule(rule="stray-markdown"),
    subject=Document(path="AGENTS.md"),
    message=@app.ProblemMessage::cut("unbundled markdown"),
  )
  let m_resolving = {
    ..view.model,
    main_surface: ResolvingDocument(ws_ref, problem),
  }
  let (m_back2, _) = step(m_resolving, ActionChosen(NavigateBack))
  assert_eq(m_back2.perspective, Plan)
  assert_eq(m_back2.main_surface, PerspectiveSurface)
}

///|
test "a sign-out asks first, and one request goes to the server" {
  let view = connected_view()
  // Only the dialog can confirm.
  view.send(SignOutConfirmed)
  assert_eq(view.take_page(), [])
  view.send(ActionChosen(SignOut))
  assert_eq(view.model.dialog, ConfirmSignOut(Asking))
  assert_eq(view.take_page(), [ShowDialog(SignOutElement)])
  view.send(SignOutConfirmed)
  assert_eq(view.model.dialog, ConfirmSignOut(Ending))
  assert_eq(view.take_page(), [EndSession])
  view.send(SignOutConfirmed)
  assert_eq(view.take_page(), [])
  assert_eq(view.waiting(), [])
}

///|
test "a sign-out that failed stays open with its reason and can run again" {
  let view = connected_view()
  view.send(ActionChosen(SignOut))
  view.send(SignOutConfirmed)
  view.take_page() |> ignore
  view.send(SignOutFailed("No answer."))
  assert_eq(view.model.dialog, ConfirmSignOut(NotEnded("No answer.")))
  view.send(SignOutConfirmed)
  assert_eq(view.take_page(), [EndSession])
  view.send(SignOutFailed("No answer."))
  view.send(CloseDialog)
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.take_page(), [HideDialog(SignOutElement), KeepFocus])
  // A late failure does not open the dialog again, and the user still sees it.
  assert_eq(view.model.notice, None)
  view.send(SignOutFailed("No answer."))
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.model.notice, Some("No answer."))
  let view = connected_view()
  for
    msg in [
      ActionChosen(SignOut),
      SignOutConfirmed,
      CloseDialog,
      ConnectionChanged(Reconnecting),
      SignOutFailed("No answer."),
    ] {
    view.send(msg)
  }
  assert_eq(view.model.notice, Some("No answer."))
}
