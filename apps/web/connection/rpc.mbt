// Proton RPC dispatch, desktop folder picker bridge, SignalR event
// subscriptions, and connection lifecycle commands.

///|
/// Formats a transport or contract failure into plain English for the user.
pub fn failure_text(failure : @proton_client.ClientFailure) -> String {
  match failure {
    RemoteFailure(message~, ..) => message
    TransportFailure(message~) => "No answer from Mission Control: \{message}"
    InvalidContract(message~)
    | ResponseDecode(message~)
    | EventDecode(message~) =>
      "Mission Control sent data that this page does not know: \{message}"
    BridgeUnavailable | RequestCancelled as other => other.message()
  }
}

///|
/// Classifies a `ClientFailure` for idempotent agent submission calls so
/// remote server refusals are cleanly separated from transport/timeout failures.
fn agent_rpc_failure(
  failure : @proton_client.ClientFailure,
) -> @state.AgentRpcFailure {
  match failure {
    RemoteFailure(message~, ..) => RemoteRefusal(message)
    TransportFailure(_)
    | InvalidContract(_)
    | ResponseDecode(_)
    | EventDecode(_)
    | BridgeUnavailable
    | RequestCancelled => Transport(failure_text(failure))
  }
}

///|
/// Starts one declarative `@state.ServerCall` over `connection` and sends the
/// resulting `@state.Msg` back through `send`.
pub fn start_server_call(
  call : @state.ServerCall,
  connection : Connection,
  send : (@state.Msg) -> Unit,
) -> Unit {
  let client = connection.client
  let failed = error => send(@state.CallFailed(failure_text(error)))
  let _ = match call {
    GitHub(epoch, intent) => {
      connection.start_github(epoch, intent, send)
      return
    }
    ReadInfo =>
      client.invoke_with_callbacks(
        @app.app_info,
        @proton_contract.EmptyRequest::{ },
        info => send(@state.InfoRead(info)),
        failed,
      )
    ClaudeSettingsCall(epoch, request) =>
      client.invoke_with_callbacks(
        @app.claude_preferences,
        request,
        reply => send(@state.ClaudePreference(Reply(epoch, Ok(reply)))),
        error => {
          send(@state.ClaudePreference(Reply(epoch, Err(failure_text(error)))))
        },
      )
    PlanIssue(epoch, request) =>
      client.invoke_with_callbacks(
        @app.issue_plan,
        request,
        reply => send(@state.IssuePlan(Reply(epoch, request.target, Ok(reply)))),
        error => {
          send(
            @state.IssuePlan(
              Reply(epoch, request.target, Err(failure_text(error))),
            ),
          )
        },
      )
    GovernanceCall(epoch, rpc) =>
      match rpc {
        ListAttestations(req) =>
          client.invoke_with_callbacks(
            @app.attest_list,
            req,
            reply => {
              send(
                @state.Governance(
                  AttestationsLoaded(epoch, req.project, Ok(reply)),
                ),
              )
            },
            error => {
              send(
                @state.Governance(
                  AttestationsLoaded(
                    epoch,
                    req.project,
                    Err(failure_text(error)),
                  ),
                ),
              )
            },
          )
        VerifyAttestation(req) =>
          client.invoke_with_callbacks(
            @app.attest_verify,
            req,
            reply => {
              send(
                @state.Governance(
                  AttestationVerified(epoch, req.project, Ok(reply)),
                ),
              )
            },
            error => {
              send(
                @state.Governance(
                  AttestationVerified(
                    epoch,
                    req.project,
                    Err(failure_text(error)),
                  ),
                ),
              )
            },
          )
        RecordAttestation(req) =>
          client.invoke_with_callbacks(
            @app.attest_record,
            req,
            reply => {
              send(
                @state.Governance(AttestRecorded(epoch, req.project, Ok(reply))),
              )
            },
            error => {
              send(
                @state.Governance(
                  AttestRecorded(epoch, req.project, Err(failure_text(error))),
                ),
              )
            },
          )
        RevokeAttestation(req) =>
          client.invoke_with_callbacks(
            @app.attest_revoke,
            req,
            reply => {
              send(
                @state.Governance(AttestRevoked(epoch, req.project, Ok(reply))),
              )
            },
            error => {
              send(
                @state.Governance(
                  AttestRevoked(epoch, req.project, Err(failure_text(error))),
                ),
              )
            },
          )
        ListFlags(req) =>
          client.invoke_with_callbacks(
            @app.flag_list,
            req,
            reply => {
              send(
                @state.Governance(FlagsLoaded(epoch, req.project, Ok(reply))),
              )
            },
            error => {
              send(
                @state.Governance(
                  FlagsLoaded(epoch, req.project, Err(failure_text(error))),
                ),
              )
            },
          )
        EvaluateFlag(req) =>
          client.invoke_with_callbacks(
            @app.flag_evaluate,
            req,
            reply => {
              send(
                @state.Governance(FlagEvaluated(epoch, req.project, Ok(reply))),
              )
            },
            error => {
              send(
                @state.Governance(
                  FlagEvaluated(epoch, req.project, Err(failure_text(error))),
                ),
              )
            },
          )
        EnableFlag(req) =>
          client.invoke_with_callbacks(
            @app.flag_enable,
            req,
            reply => {
              send(
                @state.Governance(FlagMutated(epoch, req.project, Ok(reply))),
              )
            },
            error => {
              send(
                @state.Governance(
                  FlagMutated(epoch, req.project, Err(failure_text(error))),
                ),
              )
            },
          )
        DisableFlag(req) =>
          client.invoke_with_callbacks(
            @app.flag_disable,
            req,
            reply => {
              send(
                @state.Governance(FlagMutated(epoch, req.project, Ok(reply))),
              )
            },
            error => {
              send(
                @state.Governance(
                  FlagMutated(epoch, req.project, Err(failure_text(error))),
                ),
              )
            },
          )
        ReadReleaseStatus(req) =>
          client.invoke_with_callbacks(
            @app.release_status,
            req,
            reply => {
              send(
                @state.Governance(
                  ReleaseStatusLoaded(epoch, req.project, Ok(reply)),
                ),
              )
            },
            error => {
              send(
                @state.Governance(
                  ReleaseStatusLoaded(
                    epoch,
                    req.project,
                    Err(failure_text(error)),
                  ),
                ),
              )
            },
          )
      }
    AssistSetup(epoch, request) =>
      client.invoke_with_callbacks(
        @app.setup_assist,
        request,
        offer => send(@state.SetupChanged(Assist(Reply(epoch, Ok(offer))))),
        error => {
          send(
            @state.SetupChanged(Assist(Reply(epoch, Err(failure_text(error))))),
          )
        },
      )
    RepositorySetup(epoch, request) =>
      client.invoke_with_callbacks(
        @app.repository_setup,
        request,
        report => send(@state.RepositoryChanged(Reply(epoch, Ok(report)))),
        error => {
          send(@state.RepositoryChanged(Reply(epoch, Err(failure_text(error)))))
        },
      )
    GuidedSetup(epoch, request) =>
      client.invoke_with_callbacks(
        @app.guided_setup,
        request,
        report => {
          send(@state.SetupChanged(Loaded(epoch, request.action, Ok(report))))
        },
        error => {
          send(
            @state.SetupChanged(
              Loaded(epoch, request.action, Err(failure_text(error))),
            ),
          )
        },
      )
    ReadProjects =>
      client.invoke_with_callbacks(
        @app.list_projects,
        @proton_contract.EmptyRequest::{ },
        projects => {
          send(@state.ProjectsListed(ReadOnlyArray::from_array(projects)))
        },
        failed,
      )
    ReadProfiles =>
      client.invoke_with_callbacks(
        @app.list_profiles,
        @proton_contract.EmptyRequest::{ },
        profiles => send(@state.ProfilesListed(profiles)),
        error => send(@state.ProfilesFailed(failure_text(error))),
      )
    ReadRuns(project) =>
      client.invoke_with_callbacks(
        @app.list_tracked_runs,
        project,
        runs => send(@state.TrackedListed(project, runs)),
        error => {
          send(
            @state.RunsFailed(
              project,
              "Tracked activity failed. If the server is older, upgrade and restart it. " +
              failure_text(error),
            ),
          )
        },
      )
    ReadRepositoryRuns(project) =>
      client.invoke_with_callbacks(
        @app.list_runs,
        project,
        runs => send(@state.RunsListed(project, runs)),
        error => send(@state.RunsFailed(project, failure_text(error))),
      )
    ReadWorkspaces(project) =>
      client.invoke_with_callbacks(
        @app.list_workspaces,
        project,
        workspaces => send(@state.WorkspacesListed(project, workspaces)),
        error => send(@state.WorkspacesFailed(project, failure_text(error))),
      )
    ReadWorkspaceSources(ws_ref) =>
      client.invoke_with_callbacks(
        @app.list_workspace_sources,
        ws_ref,
        sources => send(@state.SourcesListed(ws_ref.workspace, sources)),
        error => {
          send(@state.SourcesFailed(ws_ref.workspace, failure_text(error)))
        },
      )
    ReadWorkspaceIntent(ws_ref) =>
      client.invoke_with_callbacks(
        @app.list_workspace_intent,
        ws_ref,
        intent => send(@state.IntentListed(ws_ref.workspace, intent)),
        error => {
          send(@state.IntentFailed(ws_ref.workspace, failure_text(error)))
        },
      )
    ReadWorkspaceDictionary(ws_ref) =>
      client.invoke_with_callbacks(
        @app.list_workspace_dictionary,
        ws_ref,
        dict => send(@state.DictionaryListed(ws_ref.workspace, dict)),
        error => {
          send(@state.DictionaryFailed(ws_ref.workspace, failure_text(error)))
        },
      )
    ReadWorkspaceKnowledge(ws_ref) =>
      client.invoke_with_callbacks(
        @app.list_workspace_knowledge,
        ws_ref,
        kb => send(@state.KnowledgeListed(ws_ref.workspace, kb)),
        error => {
          send(@state.KnowledgeFailed(ws_ref.workspace, failure_text(error)))
        },
      )
    ImprovementCall(input) =>
      client.invoke_with_callbacks(
        @app.improvements,
        input,
        r => send(@state.Improvements(Returned(input, Ok(r)))),
        e => send(@state.Improvements(Returned(input, Err(failure_text(e))))),
      )
    AutomationCall(seq, operation) => {
      let received = (reply : @state.AutomationReply) => {
        send(@state.Automation(Reply(seq, reply)))
      }
      match operation {
        Inspect(input) =>
          client.invoke_with_callbacks(
            @app.read_triggers,
            input,
            reply => received(Entries(reply)),
            error => received(Failed(failure_text(error))),
          )
        Simulate(input) =>
          client.invoke_with_callbacks(
            @app.simulate_trigger,
            input,
            reply => received(Simulation(reply)),
            error => received(Failed(failure_text(error))),
          )
        ReviewFile(input) =>
          client.invoke_with_callbacks(
            @app.preview_trigger_edit,
            input,
            reply => received(Comparison(reply)),
            error => received(Failed(failure_text(error))),
          )
        SaveFile(input) =>
          client.invoke_with_callbacks(
            @app.save_trigger_edit,
            input,
            reply => received(Receipt(reply)),
            error => received(Failed(failure_text(error))),
          )
        ReviewAdoption(input) =>
          client.invoke_with_callbacks(
            @app.preview_adoption,
            input,
            reply => received(Impact(reply)),
            error => received(Failed(failure_text(error))),
          )
        Control(input) =>
          client.invoke_with_callbacks(
            @app.control_trigger,
            input,
            reply => received(Receipt(reply)),
            error => received(Failed(failure_text(error))),
          )
      }
    }
    ReadWorkspaceProducts(ws_ref) =>
      client.invoke_with_callbacks(
        @app.list_products,
        ws_ref,
        reply => send(@state.ProductsListed(ws_ref.workspace, reply)),
        error => {
          send(@state.ProductsFailed(ws_ref.workspace, failure_text(error)))
        },
      )
    ReadPlanning(call, request) => {
      let received = (reply : Result[@app.WorkspacePlanning, String]) => {
        send(
          @state.Roadmap(
            PlanningListed(
              request.workspace.workspace,
              request.scope,
              call,
              reply,
            ),
          ),
        )
      }
      client.invoke_with_callbacks(
        @app.list_planning,
        request,
        reply => received(Ok(reply)),
        error => received(Err(failure_text(error))),
      )
    }
    RefreshMapped(call, request) =>
      client.invoke_with_callbacks(
        @app.refresh_counterparts,
        request,
        v => {
          send(
            @state.Roadmap(Mapping(Refreshed(call, request.workspace, Ok(v)))),
          )
        },
        error => {
          send(
            @state.Roadmap(
              Mapping(
                Refreshed(call, request.workspace, Err(failure_text(error))),
              ),
            ),
          )
        },
      )
    MappingChoices(call, request) =>
      client.invoke_with_callbacks(
        @app.list_counterpart_choices,
        request,
        v => send(@state.Roadmap(Mapping(Offered(call, Ok(v))))),
        error => {
          send(@state.Roadmap(Mapping(Offered(call, Err(failure_text(error))))))
        },
      )
    PreviewMapping(call, request) =>
      client.invoke_with_callbacks(
        @app.preview_milestone_mapping,
        request,
        v => send(@state.Roadmap(Mapping(Previewed(call, Ok(v))))),
        error => {
          send(
            @state.Roadmap(Mapping(Previewed(call, Err(failure_text(error))))),
          )
        },
      )
    CreateGitHubMilestone(call, request) =>
      client.invoke_with_callbacks(
        @app.create_github_milestone,
        request,
        v => send(@state.Roadmap(Mapping(CreationReply(call, Ok(v))))),
        error => {
          send(
            @state.Roadmap(
              Mapping(CreationReply(call, Err(failure_text(error)))),
            ),
          )
        },
      )
    SaveMapping(call, request) =>
      client.invoke_with_callbacks(
        @app.save_milestone_mapping,
        request,
        v => send(@state.Roadmap(Mapping(Saved(call, Ok(v))))),
        error => {
          send(@state.Roadmap(Mapping(Saved(call, Err(failure_text(error))))))
        },
      )
    ReadMilestoneWork(call, request) =>
      client.invoke_with_callbacks(
        @app.read_milestone_work,
        request,
        reply => send(@state.Roadmap(WorkListed(call, Ok(reply)))),
        error => {
          send(@state.Roadmap(WorkListed(call, Err(failure_text(error)))))
        },
      )
    ChangeMilestoneWork(call, request) =>
      client.invoke_with_callbacks(
        @app.change_milestone_work,
        request,
        reply => send(@state.Roadmap(LinksChanged(call, Ok(reply)))),
        error => {
          send(@state.Roadmap(LinksChanged(call, Err(failure_text(error)))))
        },
      )
    RecordMilestoneResult(call, request) =>
      client.invoke_with_callbacks(
        @app.record_milestone_result,
        request,
        reply => send(@state.Roadmap(ResultRecorded(call, Ok(reply)))),
        error => {
          send(@state.Roadmap(ResultRecorded(call, Err(failure_text(error)))))
        },
      )
    CheckLedgerRecords(gen, project) =>
      client.invoke_with_callbacks(
        @app.check_ledger_records,
        project,
        reply => send(@state.LedgerRepair(CheckLoaded(gen, project, Ok(reply)))),
        error => {
          send(
            @state.LedgerRepair(
              CheckLoaded(gen, project, Err(failure_text(error))),
            ),
          )
        },
      )
    PreviewLedgerRepair(call, request) =>
      client.invoke_with_callbacks(
        @app.preview_ledger_repair,
        request,
        reply => send(@state.LedgerRepair(PreviewLoaded(call, Ok(reply)))),
        error => {
          send(
            @state.LedgerRepair(PreviewLoaded(call, Err(failure_text(error)))),
          )
        },
      )
    ConfirmLedgerRepair(call, request) =>
      client.invoke_with_callbacks(
        @app.confirm_ledger_repair,
        request,
        reply => send(@state.LedgerRepair(ConfirmReplied(call, Ok(reply)))),
        error => {
          send(
            @state.LedgerRepair(ConfirmReplied(call, Err(failure_text(error)))),
          )
        },
      )
    UndoLedgerRepair(call, request) =>
      client.invoke_with_callbacks(
        @app.undo_ledger_repair,
        request,
        reply => send(@state.LedgerRepair(UndoReplied(call, Ok(reply)))),
        error => {
          send(@state.LedgerRepair(UndoReplied(call, Err(failure_text(error)))))
        },
      )
    PrepareRepairRecordsPrompt(call, project, workspace, request) =>
      client.invoke_with_callbacks(
        @app.prepare_repair_records_prompt,
        request,
        reply => {
          send(
            @state.LedgerRepair(
              AgentPromptLoaded(call, project, workspace, Ok(reply)),
            ),
          )
        },
        error => {
          send(
            @state.LedgerRepair(
              AgentPromptLoaded(
                call,
                project,
                workspace,
                Err(failure_text(error)),
              ),
            ),
          )
        },
      )
    ApplyRepairSuggestion(call, request) =>
      client.invoke_with_callbacks(
        @app.apply_repair_suggestion,
        request,
        reply => send(@state.LedgerRepair(SuggestionApplied(call, Ok(reply)))),
        error => {
          send(
            @state.LedgerRepair(
              SuggestionApplied(call, Err(failure_text(error))),
            ),
          )
        },
      )
    ReadWorkspaceWork(ws_ref, seq) =>
      client.invoke_with_callbacks(
        @app.list_workspace_work,
        ws_ref,
        report => send(@state.WorkListed(ws_ref.project, seq, report)),
        error => {
          send(@state.WorkFailed(ws_ref.project, seq, failure_text(error)))
        },
      )
    ReadWorkspaceReviews(ws_ref, seq) =>
      client.invoke_with_callbacks(
        @app.list_workspace_reviews,
        ws_ref,
        report => send(@state.ReviewsListed(ws_ref.project, seq, report)),
        error => {
          send(@state.ReviewsFailed(ws_ref.project, seq, failure_text(error)))
        },
      )
    ReadWorkspaceDecision(ws_ref, seq) =>
      client.invoke_with_callbacks(
        @app.read_workspace_decision,
        ws_ref,
        report => send(@state.DecisionLoaded(ws_ref.workspace, seq, report)),
        error => {
          send(
            @state.DecisionFailed(ws_ref.workspace, seq, failure_text(error)),
          )
        },
      )
    SubmitReviewResponse(op_id, target, req) =>
      client.invoke_with_callbacks(
        @app.submit_review_response,
        req,
        reply => send(@state.ReviewResponseReplied(op_id, target, reply)),
        error => {
          send(@state.ReviewResponseFailed(op_id, target, failure_text(error)))
        },
      )
    PreviewProductDraft(seq, req) =>
      client.invoke_with_callbacks(
        @app.preview_product_draft,
        req,
        preview => {
          send(
            @state.ProductPreviewReplied(req.workspace.workspace, seq, preview),
          )
        },
        error => {
          send(
            @state.ProductPreviewFailed(
              req.workspace.workspace,
              seq,
              failure_text(error),
            ),
          )
        },
      )
    PreviewProductAssistSubset(seq, req) =>
      client.invoke_with_callbacks(
        @app.preview_product_draft,
        req,
        preview => {
          send(
            @state.ProductAssistSubsetPreviewReplied(
              req.workspace.workspace,
              seq,
              preview,
            ),
          )
        },
        error => {
          send(
            @state.ProductAssistSubsetPreviewFailed(
              req.workspace.workspace,
              seq,
              failure_text(error),
            ),
          )
        },
      )
    ListFormAssistProviders(gen, req) =>
      client.invoke_with_callbacks(
        @app.list_agent_providers,
        req,
        providers => {
          send(
            @state.FormAssistProvidersLoaded(
              gen,
              ReadOnlyArray::from_array(providers),
            ),
          )
        },
        error => {
          send(@state.FormAssistProvidersFailed(gen, failure_text(error)))
        },
      )
    SaveProductResource(req) =>
      client.invoke_with_callbacks(
        @app.save_product_resource,
        req,
        reply => {
          send(@state.ProductMutationReplied(req.workspace.workspace, reply))
        },
        error => {
          send(
            @state.ProductMutationFailed(
              req.workspace.workspace,
              failure_text(error),
            ),
          )
        },
      )
    ArchiveProductResource(req) =>
      client.invoke_with_callbacks(
        @app.archive_product_resource,
        req,
        reply => {
          send(@state.ProductMutationReplied(req.workspace.workspace, reply))
        },
        error => {
          send(
            @state.ProductMutationFailed(
              req.workspace.workspace,
              failure_text(error),
            ),
          )
        },
      )
    RestoreProductResource(req) =>
      client.invoke_with_callbacks(
        @app.restore_product_resource,
        req,
        reply => {
          send(@state.ProductMutationReplied(req.workspace.workspace, reply))
        },
        error => {
          send(
            @state.ProductMutationFailed(
              req.workspace.workspace,
              failure_text(error),
            ),
          )
        },
      )
    BinProductResource(req) =>
      client.invoke_with_callbacks(
        @app.bin_product_resource,
        req,
        reply => {
          send(@state.ProductMutationReplied(req.workspace.workspace, reply))
        },
        error => {
          send(
            @state.ProductMutationFailed(
              req.workspace.workspace,
              failure_text(error),
            ),
          )
        },
      )
    PurgeProductTrash(req) =>
      client.invoke_with_callbacks(
        @app.purge_product_trash,
        req,
        reply => {
          send(@state.ProductMutationReplied(req.workspace.workspace, reply))
        },
        error => {
          send(
            @state.ProductMutationFailed(
              req.workspace.workspace,
              failure_text(error),
            ),
          )
        },
      )
    CreateDictionaryConcept(req) =>
      client.invoke_with_callbacks(
        @app.add_dictionary_concept,
        req,
        dict => {
          send(
            @state.LiveConceptAdded(
              req.workspace.workspace,
              req.pref_label,
              dict,
            ),
          )
        },
        error => send(@state.LiveConceptAddFailed(failure_text(error))),
      )
    EvaluateWorkspaceSdlc(ws_ref) =>
      client.invoke_with_callbacks(
        @app.evaluate_workspace_sdlc,
        ws_ref,
        eval => send(@state.SdlcEvaluated(ws_ref.workspace, eval)),
        error => {
          match error {
            ResponseDecode(message~)
            | InvalidContract(message~)
            | EventDecode(message~) =>
              send(
                @state.SdlcDecodeFailed(
                  ws_ref.workspace,
                  EvaluateWorkspaceSdlc,
                  message,
                ),
              )
            other =>
              send(@state.SdlcFailed(ws_ref.workspace, failure_text(other)))
          }
        },
      )
    PersistWorkspaceWorkflow(req) =>
      client.invoke_with_callbacks(
        @app.save_workspace_workflow,
        req,
        eval => send(@state.SdlcEvaluated(req.workspace.workspace, eval)),
        error => {
          match error {
            ResponseDecode(message~)
            | InvalidContract(message~)
            | EventDecode(message~) =>
              send(
                @state.SdlcDecodeFailed(
                  req.workspace.workspace,
                  SaveWorkspaceWorkflow,
                  message,
                ),
              )
            other =>
              send(
                @state.SdlcFailed(req.workspace.workspace, failure_text(other)),
              )
          }
        },
      )
    Add(path) =>
      client.invoke_with_callbacks(
        @app.add_project,
        { path, title: None, caption: None, },
        added => send(@state.ProjectAdded(path~, added)),
        error => send(@state.AddFailed(path~, failure_text(error))),
      )
    RecordOpen(id) =>
      client.invoke_with_callbacks(@app.open_project, id, _ => (), failed)
    RecordOpenWorkspace(ws_ref) =>
      client.invoke_with_callbacks(@app.open_workspace, ws_ref, _ => (), failed)
    Remove(id) =>
      client.invoke_with_callbacks(
        @app.remove_project,
        id,
        _ => send(@state.ProjectRemoved(id)),
        error => send(@state.RemoveFailed(id, failure_text(error))),
      )
    ReadDiagnostics =>
      client.invoke_with_callbacks(
        @app.list_diagnostics,
        @proton_contract.EmptyRequest::{ },
        snapshot => send(@state.DiagnosticsLoaded(snapshot)),
        error => send(@state.DiagnosticsFailed(failure_text(error))),
      )
    ReadProcesses(epoch) =>
      client.invoke_with_callbacks(
        @app.list_process_activity,
        @proton_contract.EmptyRequest::{ },
        sample => send(@state.ProcessesRead(epoch, Some(sample))),
        _ => send(@state.ProcessesRead(epoch, None)),
      )
    ReadActivity =>
      client.invoke_with_callbacks(
        @app.list_activity,
        @proton_contract.EmptyRequest::{ },
        snapshot => send(@state.ActivityLoaded(snapshot)),
        error => send(@state.ActivityFailed(failure_text(error))),
      )
    ReadWorkspaceProblems(ws_ref, generation) =>
      client.invoke_with_callbacks(
        @app.list_workspace_problems,
        ws_ref,
        reply => {
          send(@state.ProblemsLoaded(ws_ref.workspace, generation, reply))
        },
        error => {
          send(
            @state.ProblemsFailed(
              ws_ref.workspace,
              generation,
              failure_text(error),
            ),
          )
        },
      )
    StopInstance(instance) =>
      client.invoke_with_callbacks(
        @app.stop_instance,
        { instance, },
        result => send(@state.InstanceStopped(result)),
        error => send(@state.InstanceStopFailed(instance, failure_text(error))),
      )
    LaunchInstanceLink(instance) =>
      client.invoke_with_callbacks(
        @app.instance_launch_link,
        { instance, },
        result => send(@state.InstanceLaunchLinkReady(result)),
        error => {
          send(@state.InstanceLaunchFailed(instance, failure_text(error)))
        },
      )
    BindCheckout(req_id, req) =>
      client.invoke_with_callbacks(
        @app.bind_workspace,
        req,
        mutation => send(@state.WorkspaceMutated(req_id, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    BindBranch(req_id, req) =>
      client.invoke_with_callbacks(
        @app.bind_existing_branch,
        req,
        mutation => send(@state.WorkspaceMutated(req_id, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    ConfirmSaved(req_id, req) =>
      client.invoke_with_callbacks(
        @app.confirm_workspaces,
        req,
        mutation => send(@state.WorkspaceMutated(req_id, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    ForgetCheckout(req_id, req) =>
      client.invoke_with_callbacks(
        @app.forget_workspace,
        req,
        mutation => send(@state.WorkspaceMutated(req_id, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    ReadChoices(req_id, req) =>
      client.invoke_with_callbacks(
        @app.read_workspace_choices,
        req,
        mutation => send(@state.ChoicesRead(req_id, req.project, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    CreateWorkspace(req_id, req) =>
      client.invoke_with_callbacks(
        @app.create_workspace,
        req,
        mutation => send(@state.WorkspaceMutated(req_id, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    RenameWorkspace(req_id, req) =>
      client.invoke_with_callbacks(
        @app.rename_workspace,
        req,
        mutation => send(@state.WorkspaceMutated(req_id, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    ResetWorkspace(req_id, req) =>
      client.invoke_with_callbacks(
        @app.reset_workspace,
        req,
        mutation => send(@state.WorkspaceMutated(req_id, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    DeleteWorkspace(req_id, req) =>
      client.invoke_with_callbacks(
        @app.delete_workspace,
        req,
        mutation => send(@state.WorkspaceMutated(req_id, mutation)),
        error => {
          send(@state.WorkspaceMutationFailed(req_id, failure_text(error)))
        },
      )
    ReadUiConfig(req) =>
      client.invoke_with_callbacks(
        @app.get_ui_config,
        req,
        cfg => send(@state.UiConfigLoaded(cfg)),
        error => send(@state.UiConfigFailed(failure_text(error))),
      )
    SaveUiConfig(req) =>
      client.invoke_with_callbacks(
        @app.save_ui_config,
        req,
        cfg => send(@state.UiConfigSaved(req.scope, cfg)),
        error => send(@state.UiConfigSaveFailed(failure_text(error))),
      )
    ReadConfigFiles(req) =>
      client.invoke_with_callbacks(
        @app.list_config_files,
        req,
        files => send(@state.ConfigFilesLoaded(req.workspace, files)),
        error => {
          send(@state.ConfigFilesFailed(req.workspace, failure_text(error)))
        },
      )
    SaveConfigFile(req) =>
      client.invoke_with_callbacks(
        @app.save_config_file,
        req,
        files => {
          send(
            @state.ConfigFileSaved(req.workspace, req.scope, req.content, files),
          )
        },
        error => {
          send(@state.ConfigFileSaveFailed(req.workspace, failure_text(error)))
        },
      )
    ReadWorkspaceComments(ws_ref) =>
      client.invoke_with_callbacks(
        @app.list_workspace_comments,
        ws_ref,
        comments => send(@state.CommentsListed(ws_ref.workspace, comments)),
        error => {
          send(@state.CommentsFailed(ws_ref.workspace, failure_text(error)))
        },
      )
    ReadReviewFiles(generation, req) =>
      client.invoke_with_callbacks(
        @app.read_review_files,
        req,
        files => send(@state.ReviewFilesRead(generation, Ok(files))),
        error => {
          send(@state.ReviewFilesRead(generation, Err(failure_text(error))))
        },
      )
    ReadWorkspaceSource(req) =>
      client.invoke_with_callbacks(
        @app.read_workspace_source,
        { workspace: req.workspace, path: req.path, },
        reply => send(@state.WorkspaceSourceRead(req, Ok(reply.text))),
        error => send(@state.WorkspaceSourceRead(req, Err(failure_text(error)))),
      )
    ReadDocumentText(req) => {
      let key : @state.CommentDocKey = {
        workspace: req.workspace.workspace,
        path: req.path,
      }
      client.invoke_with_callbacks(
        @app.read_document_text,
        req,
        text => send(@state.DocumentTextRead(key, text)),
        error => send(@state.DocumentTextFailed(key, failure_text(error))),
      )
    }
    ReadResourceView(req) => {
      let key : @state.CommentDocKey = {
        workspace: req.workspace.workspace,
        path: req.path,
      }
      client.invoke_with_callbacks(
        @app.read_resource_view,
        req,
        reply => send(@state.ResourceViewRead(key, reply)),
        error => {
          match error {
            ResponseDecode(message~)
            | InvalidContract(message~)
            | EventDecode(message~) =>
              send(@state.ResourceViewDecodeFailed(key, message))
            other => send(@state.ResourceViewFailed(key, failure_text(other)))
          }
        },
      )
    }
    ReadScorecard(req) =>
      client.invoke_with_callbacks(
        @app.read_scorecard,
        req,
        reply => {
          match req.target {
            Document(path~) =>
              send(
                @state.ScorecardRead(
                  { workspace: req.workspace.workspace, path, },
                  reply,
                ),
              )
            Item(item_id~) =>
              send(
                @state.ItemScorecardRead(
                  req.workspace.workspace,
                  item_id,
                  reply,
                ),
              )
            Workspace => ()
          }
        },
        error => {
          match req.target {
            Document(path~) => {
              let key : @state.CommentDocKey = {
                workspace: req.workspace.workspace,
                path,
              }
              match error {
                ResponseDecode(message~)
                | InvalidContract(message~)
                | EventDecode(message~) =>
                  send(@state.ScorecardDecodeFailed(key, message))
                other => send(@state.ScorecardFailed(key, failure_text(other)))
              }
            }
            Item(item_id~) =>
              match error {
                ResponseDecode(message~)
                | InvalidContract(message~)
                | EventDecode(message~) =>
                  send(
                    @state.ItemScorecardDecodeFailed(
                      req.workspace.workspace,
                      item_id,
                      message,
                    ),
                  )
                other =>
                  send(
                    @state.ItemScorecardFailed(
                      req.workspace.workspace,
                      item_id,
                      failure_text(other),
                    ),
                  )
              }
            Workspace => ()
          }
        },
      )
    ReadRulePlan(ws_ref, scope, generation) =>
      client.invoke_with_callbacks(
        @app.read_rule_plan,
        { workspace: ws_ref, scope, },
        reply => {
          send(@state.RulePlanRead(ws_ref.workspace, scope, generation, reply))
        },
        error => {
          match error {
            ResponseDecode(message~)
            | InvalidContract(message~)
            | EventDecode(message~) =>
              send(
                @state.RulePlanDecodeFailed(
                  ws_ref.workspace,
                  scope,
                  generation,
                  message,
                ),
              )
            other =>
              send(
                @state.RulePlanFailed(
                  ws_ref.workspace,
                  scope,
                  generation,
                  failure_text(other),
                ),
              )
          }
        },
      )
    ReadRuleDefinition(ws_ref, target, generation) =>
      client.invoke_with_callbacks(
        @app.read_rule_definition,
        { workspace: ws_ref, target, },
        reply => {
          send(
            @state.RuleDefinitionRead(
              ws_ref.workspace,
              target,
              generation,
              reply,
            ),
          )
        },
        error => {
          match error {
            ResponseDecode(message~)
            | InvalidContract(message~)
            | EventDecode(message~) =>
              send(
                @state.RuleDefinitionDecodeFailed(
                  ws_ref.workspace,
                  target,
                  generation,
                  message,
                ),
              )
            other =>
              send(
                @state.RuleDefinitionFailed(
                  ws_ref.workspace,
                  target,
                  generation,
                  failure_text(other),
                ),
              )
          }
        },
      )
    AddComment(req, write) => {
      let ws = req.workspace.workspace
      client.invoke_with_callbacks(
        @app.add_comment,
        req,
        comments => send(@state.CommentsWritten(ws, write, comments)),
        error => send(@state.CommentWriteFailed(ws, write, failure_text(error))),
      )
    }
    SetThreadState(req) => {
      let ws = req.workspace.workspace
      client.invoke_with_callbacks(
        @app.set_thread_state,
        req,
        comments => send(@state.CommentsWritten(ws, ThreadStateWrite, comments)),
        error => {
          send(
            @state.CommentWriteFailed(ws, ThreadStateWrite, failure_text(error)),
          )
        },
      )
    }
    AttachResource(req) => {
      let ws = req.workspace.workspace
      client.invoke_with_callbacks(
        @app.attach_resource,
        req,
        comments => send(@state.CommentsWritten(ws, AttachWrite, comments)),
        error => {
          send(@state.CommentWriteFailed(ws, AttachWrite, failure_text(error)))
        },
      )
    }
    ConvertNotesLog(req) => {
      let ws = req.workspace
      client.invoke_with_callbacks(
        @app.convert_notes_log,
        req,
        comments => send(@state.CommentsWritten(ws, ConvertWrite, comments)),
        error => {
          send(@state.CommentWriteFailed(ws, ConvertWrite, failure_text(error)))
        },
      )
    }
    ListAgentProviders(gen, req) =>
      client.invoke_with_callbacks(
        @app.list_agent_providers,
        req,
        providers => {
          send(
            @state.AgentCatalogReply(
              gen,
              @state.AgentProvidersLoaded(ReadOnlyArray::from_array(providers)),
            ),
          )
        },
        error => {
          send(
            @state.AgentCatalogReply(
              gen,
              @state.AgentProvidersFailed(failure_text(error)),
            ),
          )
        },
      )
    ListAgentActions(gen, req) =>
      client.invoke_with_callbacks(
        @app.list_agent_actions,
        req,
        actions => {
          send(
            @state.AgentCatalogReply(
              gen,
              @state.AgentActionsLoaded(ReadOnlyArray::from_array(actions)),
            ),
          )
        },
        error => {
          send(
            @state.AgentCatalogReply(
              gen,
              @state.AgentActionsFailed(failure_text(error)),
            ),
          )
        },
      )
    ListAgentSessions(gen, req) =>
      client.invoke_with_callbacks(
        @app.list_agent_sessions,
        req,
        sessions => {
          send(
            @state.AgentCatalogReply(
              gen,
              @state.AgentSessionsLoaded(ReadOnlyArray::from_array(sessions)),
            ),
          )
        },
        error => {
          send(
            @state.AgentCatalogReply(
              gen,
              @state.AgentSessionsFailed(failure_text(error)),
            ),
          )
        },
      )
    ReadAgentSession(session_id, generation, req) =>
      client.invoke_with_callbacks(
        @app.read_agent_session,
        req,
        detail => send(@state.AgentSessionRead(session_id, generation, detail)),
        error => {
          send(
            @state.AgentSessionReadFailed(
              session_id,
              generation,
              failure_text(error),
            ),
          )
        },
      )
    StartAgentSession(req_id, req) =>
      client.invoke_with_callbacks(
        @app.start_agent_session,
        req,
        reply => send(@state.AgentStartSucceeded(req_id, reply)),
        error => send(@state.AgentStartFailed(req_id, agent_rpc_failure(error))),
      )
    SendAgentTurn(req_id, req) =>
      client.invoke_with_callbacks(
        @app.send_agent_turn,
        req,
        reply => send(@state.AgentTurnSucceeded(req_id, reply)),
        error => send(@state.AgentTurnFailed(req_id, agent_rpc_failure(error))),
      )
    CancelAgentSession(req) =>
      client.invoke_with_callbacks(
        @app.cancel_agent_session,
        req,
        reply => send(@state.AgentCancelSucceeded(reply)),
        error => send(@state.AgentCancelFailed(failure_text(error))),
      )
    ApplyAgentProposal(req) =>
      client.invoke_with_callbacks(
        @app.apply_agent_proposal,
        req,
        reply => send(@state.AgentProposalApplied(reply)),
        error => send(@state.AgentProposalApplyFailed(failure_text(error))),
      )
    Stop =>
      client.invoke_with_callbacks(
        @app.stop_app,
        @proton_contract.EmptyRequest::{ },
        _ => send(@state.AppStopping),
        failed,
      )
  }
}

///|
/// Asks the desktop host for a folder using the desktop Proton bridge.
pub fn ask_desktop_folder(send : (@state.Msg) -> Unit) -> Unit {
  let _ = @proton_client.desktop.invoke_with_callbacks(
    @app.choose_folder,
    @proton_contract.EmptyRequest::{ },
    chosen => send(@state.FolderChosen(chosen)),
    error => send(@state.BrowseFailed(failure_text(error))),
  )
}

///|
/// Runs the connection loop until it reaches a terminal state (`Restarted` or
/// `Stopped`), forwarding state transitions as `@state.ConnectionChanged`.
pub fn run_connection_cmd(
  connection : Connection,
  emit : @cmd.Emit[@state.Msg],
) -> @cmd.Cmd {
  @cmd.custom_cmd(scheduler => {
    let send = msg => scheduler.add(emit(msg))
    @js_async.Promise::from_async(() => {
      (connection.run)(state => send(@state.ConnectionChanged(state))) catch {
        error =>
          send(
            @state.ConnectionFailed("Mission Control cannot connect: \{error}"),
          )
      }
    })
    |> ignore
  })
}

///|
/// Subscribes to live server push events on `connection`.
pub fn server_subscriptions(
  connection : Connection,
  emit : @cmd.Emit[@state.Msg],
) -> @sub.Sub {
  let client = connection.client
  let failed = error => emit(@state.CallFailed(failure_text(error)))
  @sub.batch([
    @proton_rabbita.subscribe(
      @app.projects_changed,
      projects => {
        emit(@state.ProjectsListed(ReadOnlyArray::from_array(projects)))
      },
      failed,
      client~,
    ),
    @proton_rabbita.subscribe(
      @app.workspaces_changed,
      changed => emit(@state.WorkspacesChanged(changed)),
      failed,
      client~,
    ),
    @proton_rabbita.subscribe(
      @app.project_shown,
      shown => emit(@state.ProjectShown(shown)),
      failed,
      client~,
    ),
    @proton_rabbita.subscribe(
      @app.app_stopping,
      _ => emit(@state.AppStopping),
      failed,
      client~,
    ),
    @proton_rabbita.subscribe(
      @app.diagnostic_recorded,
      entry => emit(@state.DiagnosticRecorded(entry)),
      failed,
      client~,
    ),
    @proton_rabbita.subscribe(
      @app.agent_session_event,
      ev => emit(@state.AgentSessionEventReceived(ev)),
      failed,
      client~,
    ),
    @proton_rabbita.subscribe(
      @app.ledger_check_changed,
      check => emit(@state.LedgerCheckChanged(check)),
      failed,
      client~,
    ),
  ])
}

///|
/// Marks the connection permanently stopped.
pub fn end_connection_cmd(connection : Connection) -> @cmd.Cmd {
  @cmd.custom_cmd(_ => (connection.stopped)())
}
