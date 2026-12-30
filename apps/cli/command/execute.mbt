///|
fn parse_error_outcome(err : @contracts.CommandError) -> Outcome {
  match err {
    UnknownCommand(words) =>
      {
        lines: [
          Stderr("mission-control: unknown command '\{words}'"),
          Stderr(usage()),
        ],
        exit: ExitCode::usage(),
      }
    MissingVerb(noun) =>
      { lines: [Stderr(noun_usage(noun))], exit: ExitCode::usage(), }
  }
}

///|
/// Runs one invocation. `args` does not include the program name.
pub async fn execute(args : ArrayView[String], host : Host) -> Outcome {
  execute_with_provider(args, host)
}

///|
/// Run an invocation with an optional host for explicitly permitted source providers.
pub async fn execute_with_provider(
  args : ArrayView[String],
  host : Host,
  provider? : async (@request.ProviderPermit, @analysis.Collection, Bytes) -> &@analysis.Provider noraise,
) -> Outcome {
  let help_target = @contracts.Command::parse_help(args) catch {
    err => return parse_error_outcome(err)
  }
  match help_target {
    Some(TopLevel) =>
      return { lines: [Stdout(usage())], exit: ExitCode::success(), }
    Some(Group(noun)) =>
      return { lines: [Stdout(noun_usage(noun))], exit: ExitCode::success(), }
    Some(CommandHelp(command)) =>
      return {
        lines: [Stdout(command_usage(command))],
        exit: ExitCode::success(),
      }
    None => ()
  }
  let (command, rest) = @contracts.Command::parse(args) catch {
    err => return parse_error_outcome(err)
  }
  let request = @request.Request::parse(command, rest) catch {
    e => return usage_failure(command, e)
  }
  match request {
    Help => { lines: [Stdout(usage())], exit: ExitCode::success(), }
    CommandHelp(c) =>
      { lines: [Stdout(command_usage(c))], exit: ExitCode::success(), }
    Version =>
      {
        lines: [Stdout("mission-control " + @contracts.build_description())],
        exit: ExitCode::success(),
      }
    ConfigShow(format) => config_show(host, format)
    ConfigClaude(r) =>
      config_claude(host, r) catch {
        e => usage_failure(command, e)
      }
    Validate(r) => kb_validate(host, r)
    RulesList(r) => rules_list(host, r)
    RulesShow(name, r) => rules_show(host, name, r)
    RulesCheck(paths, format) => rules_check(host, paths, format)
    RulesTest(paths, format) => rules_test(host, paths, format)
    ProfilesList(format) => profiles_list(format)
    ProfilesShow(name, format) => profiles_show(name, format)
    // These commands find a wrong value of a variable, and a folder that is not a path
    // on the platform.
    ProjectAdd(r) =>
      project_add(host, r) catch {
        e => usage_failure(command, e)
      }
    ProjectRemove(project, r) =>
      project_remove(host, project, r) catch {
        e => usage_failure(command, e)
      }
    ProjectList(r) =>
      project_list(host, r) catch {
        e => usage_failure(command, e)
      }
    ProjectShow(project, r) =>
      project_show(host, project, r) catch {
        e => usage_failure(command, e)
      }
    WorkspaceList(project, r) =>
      workspace_list(host, project, r) catch {
        e => usage_failure(command, e)
      }
    WorkspaceShow(workspace, r) =>
      workspace_show(host, workspace, r) catch {
        e => usage_failure(command, e)
      }
    WorkspaceSources(workspace, r) =>
      workspace_sources(host, workspace, r) catch {
        e => usage_failure(command, e)
      }
    WorkspaceAdd(project, path, r) =>
      workspace_add(host, project, path, r) catch {
        e => usage_failure(command, e)
      }
    WorkspaceForget(ws, r) => workspace_forget(host, ws, r)
    WorkspaceCreate(r) =>
      workspace_create(host, r) catch {
        e => usage_failure(command, e)
      }
    WorkspaceRename(r) =>
      workspace_rename(host, r) catch {
        e => usage_failure(command, e)
      }
    WorkspaceReset(r) =>
      workspace_reset(host, r) catch {
        e => usage_failure(command, e)
      }
    WorkspaceDelete(r) =>
      workspace_delete(host, r) catch {
        e => usage_failure(command, e)
      }
    RunList(project, r) =>
      run_list(host, project, r) catch {
        e => usage_failure(command, e)
      }
    RunStart(r) => run_start(host, r) catch { e => usage_failure(command, e) }
    RunAdvance(r) =>
      run_advance(host, r) catch {
        e => usage_failure(command, e)
      }
    RunRecordStep(r) =>
      run_record_step(host, r) catch {
        e => usage_failure(command, e)
      }
    RunShow(r) => run_show(host, r) catch { e => usage_failure(command, e) }
    Automation(r) =>
      automation(host, r) catch {
        e => usage_failure(command, e)
      }
    RunAudit(r) => run_audit(host, r) catch { e => usage_failure(command, e) }
    ProductList(r) =>
      product_list(host, r) catch {
        e => usage_failure(command, e)
      }
    ProductCreate(r) =>
      product_create(host, r) catch {
        e => usage_failure(command, e)
      }
    ProductUpdate(r) =>
      product_update(host, r) catch {
        e => usage_failure(command, e)
      }
    ProductArchive(r) =>
      product_archive(host, r) catch {
        e => usage_failure(command, e)
      }
    ProductRestore(r) =>
      product_restore(host, r) catch {
        e => usage_failure(command, e)
      }
    ProductBin(r) =>
      product_bin(host, r) catch {
        e => usage_failure(command, e)
      }
    ProductTrash(r) =>
      product_trash(host, r) catch {
        e => usage_failure(command, e)
      }
    ProductPurge(r) =>
      product_purge(host, r) catch {
        e => usage_failure(command, e)
      }
    PlanningList(r) =>
      planning_list(host, r) catch {
        e => usage_failure(command, e)
      }
    PlanningMap(r) | PlanningUnmap(r) =>
      planning_map(host, r) catch {
        e => usage_failure(command, e)
      }
    PlanningCreateGitHub(r) =>
      planning_create_github(host, r) catch {
        e => usage_failure(command, e)
      }
    PlanningCounterparts(r) =>
      planning_counterparts(host, r) catch {
        e => usage_failure(command, e)
      }
    WorkflowList(project, r) =>
      workflow_list(host, project, r) catch {
        e => usage_failure(command, e)
      }
    WorkflowShow(r) =>
      workflow_show(host, r) catch {
        e => usage_failure(command, e)
      }
    WorkflowValidate(project, r) =>
      workflow_validate(host, project, r) catch {
        e => usage_failure(command, e)
      }
    WorkflowEffective(r) =>
      workflow_effective(host, r) catch {
        e => usage_failure(command, e)
      }
    IntentStatus(r) =>
      intent_status(host, r) catch {
        e => usage_failure(command, e)
      }
    IntentAdopt(r) =>
      intent_adopt(host, r) catch {
        e => usage_failure(command, e)
      }
    IntentMaterialize(r) =>
      intent_materialize(host, r) catch {
        e => usage_failure(command, e)
      }
    IntentReconcile(r) =>
      intent_reconcile(host, r) catch {
        e => usage_failure(command, e)
      }
    Work(r) => work_command(host, r) catch { e => usage_failure(command, e) }
    LedgerDiscover(r) =>
      ledger_discover(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerRevise(r) =>
      ledger_revise(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerDefer(r) =>
      ledger_disposition(host, r, withdraw=false) catch {
        e => usage_failure(command, e)
      }
    LedgerWithdraw(r) =>
      ledger_disposition(host, r, withdraw=true) catch {
        e => usage_failure(command, e)
      }
    LedgerHandoff(r) =>
      ledger_handoff(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerShow(r) =>
      ledger_show(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerList(project, r) =>
      ledger_list(host, project, r) catch {
        e => usage_failure(command, e)
      }
    LedgerEffort(r) =>
      ledger_effort(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerLink(r) =>
      ledger_link(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerUnlink(r) =>
      ledger_unlink(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerObserve(r) =>
      ledger_observe(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerCorrect(r) =>
      ledger_correct(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerLinks(r) =>
      ledger_links(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerCheck(r) =>
      ledger_check(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerRepairPreview(r) =>
      ledger_repair_preview(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerRepairConfirm(r) =>
      ledger_repair_confirm(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerRepairUndo(r) =>
      ledger_repair_undo(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerPublishPreview(r) =>
      ledger_publish_preview(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerPublishConfirm(r) =>
      ledger_publish_confirm(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerPublishSync(r) =>
      ledger_publish_sync(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerPublishStatus(r) =>
      ledger_publish_status(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerReportHandoffs(r) =>
      ledger_report_handoffs(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerReportProgress(r) =>
      ledger_report_progress(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerReportOutcomes(r) =>
      ledger_report_outcomes(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerReportHistory(r) =>
      ledger_report_history(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerReportRebuildIndex(r) =>
      ledger_report_rebuild_index(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerArchiveComplete(r) =>
      ledger_archive_complete(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerArchiveHold(r) =>
      ledger_archive_hold(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerArchivePreview(r) =>
      ledger_archive_preview(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerArchiveConfirm(r) =>
      ledger_archive_confirm(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerArchiveCompact(r) =>
      ledger_archive_compact(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerArchiveShow(r) =>
      ledger_archive_show(host, r) catch {
        e => usage_failure(command, e)
      }
    LedgerArchiveRestore(r) =>
      ledger_archive_restore(host, r) catch {
        e => usage_failure(command, e)
      }
    DictionaryShow(r) =>
      dictionary_show(host, r) catch {
        e => usage_failure(command, e)
      }
    DictionaryAdd(r) =>
      dictionary_edit(
        host,
        r.scope,
        Add,
        Add(
          label=r.label,
          definition=r.definition,
          alt_labels=r.alt_labels,
          file=r.file,
          iri=r.iri,
        ),
      ) catch {
        e => usage_failure(command, e)
      }
    DictionaryAlias(r) =>
      dictionary_edit(host, r.scope, Alias, Alias(term=r.term, label=r.label)) catch {
        e => usage_failure(command, e)
      }
    DictionaryDeprecate(r) =>
      dictionary_edit(
        host,
        r.scope,
        Deprecate,
        Deprecate(term=r.term, replaced_by=r.replaced_by),
      ) catch {
        e => usage_failure(command, e)
      }
    DictionaryAudit(r) =>
      dictionary_audit(host, r) catch {
        e => usage_failure(command, e)
      }
    DictionaryFormat(r) =>
      dictionary_format(host, r) catch {
        e => usage_failure(command, e)
      }
    Web(r) => web(host, r) catch { e => usage_failure(command, e) }
    Token(r) => token(host, r) catch { e => usage_failure(command, e) }
    Desktop(r) => desktop(host, r) catch { e => usage_failure(command, e) }
    DesktopInstall(r) =>
      desktop_install(host, r) catch {
        e => usage_failure(command, e)
      }
    DesktopUpdate(r) =>
      desktop_update(host, r) catch {
        e => usage_failure(command, e)
      }
    Stop(r) => stop(host, r) catch { e => usage_failure(command, e) }
    Serve(r) => serve(host, r) catch { e => usage_failure(command, e) }
    Mcp(r) => mcp_serve(host, r) catch { e => usage_failure(command, e) }
    Status(r) => status(host, r)
    Dry(permit, format) => {
      let out = Writer::new(format)
      let input = @utf8.encode((host.read_stdin)())
      try {
        let collection = @analysis.Collection::parse(input)
        let selected = match (permit, provider, collection.needs_provider()) {
          (Some(grant), Some(load), true) =>
            Some(load(grant, collection, input))
          _ => None
        }
        let report = collection.assess(provider?=selected)
        out.record(DryReport(report), dry_summary(report))
        out.done(ExitCode::success())
      } catch {
        @analysis.Invalid(reason) => out.fail("dry: " + reason)
      }
    }
    RepositorySetup(target, options, mode, r) =>
      run_repository_setup(host, target, options, mode, r) catch {
        e => usage_failure(command, e)
      }
    Setup(folder, status, r) =>
      run_setup(host, folder, status, r) catch {
        e => usage_failure(command, e)
      }
    Doctor(r) => doctor_run(host, r)
    AgentProviders(r) =>
      agent_providers(host, r) catch {
        e => usage_failure(command, e)
      }
    AgentActions(r) =>
      agent_actions(host, r) catch {
        e => usage_failure(command, e)
      }
    AgentStart(r) =>
      agent_start(host, r) catch {
        e => usage_failure(command, e)
      }
    AgentSend(r) => agent_send(host, r) catch { e => usage_failure(command, e) }
    AgentSessions(r) =>
      agent_sessions(host, r) catch {
        e => usage_failure(command, e)
      }
    AgentShow(r) => agent_show(host, r) catch { e => usage_failure(command, e) }
    AgentCancel(r) =>
      agent_cancel(host, r) catch {
        e => usage_failure(command, e)
      }
    AgentApply(r) =>
      agent_apply(host, r) catch {
        e => usage_failure(command, e)
      }
    ToolList(r) => tool_list(host, r) catch { e => usage_failure(command, e) }
    ToolDescribe(r) =>
      tool_describe(host, r) catch {
        e => usage_failure(command, e)
      }
    ToolCall(r) => tool_call(host, r) catch { e => usage_failure(command, e) }
    DecisionEvaluate(r) =>
      decision_evaluate(host, r) catch {
        e => usage_failure(command, e)
      }
    DecisionReplay(r) => decision_replay(host, r)
    AttestRecord(r) =>
      attest_record(host, r) catch {
        e => usage_failure(command, e)
      }
    AttestList(r) =>
      attest_list(host, r) catch {
        e => usage_failure(command, e)
      }
    AttestShow(r) =>
      attest_show(host, r) catch {
        e => usage_failure(command, e)
      }
    AttestVerify(r) =>
      attest_verify(host, r) catch {
        e => usage_failure(command, e)
      }
    AttestRevoke(r) =>
      attest_revoke(host, r) catch {
        e => usage_failure(command, e)
      }
    AttestPublish(r) =>
      attest_publish(host, r) catch {
        e => usage_failure(command, e)
      }
    ReleaseStatus(r) =>
      release_status_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    ReleaseChannels(r) =>
      release_channels_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    ReleasePromote(r) =>
      release_promote_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    ReleaseVerifyPostRelease(r) =>
      release_verify_post_release_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    FlagList(r) =>
      flag_list_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    FlagShow(r) =>
      flag_show_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    FlagSet(r) => flag_set_cmd(host, r) catch { e => usage_failure(command, e) }
    FlagEnable(r) =>
      flag_enable_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    FlagDisable(r) =>
      flag_disable_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    FlagEvaluate(r) =>
      flag_evaluate_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    FlagPublish(r) =>
      flag_publish_cmd(host, r) catch {
        e => usage_failure(command, e)
      }
    CampaignBriefing(r) => campaign_briefing_cmd(host, r)
  }
}

///|
/// The end of a command that the user did not use correctly.
fn usage_failure(
  command : @contracts.Command,
  error : @request.UsageError,
) -> Outcome {
  {
    lines: [
      Stderr("mission-control: \{error.message()}"),
      Stderr("Run 'mission-control \{command.path_text()} --help' for help."),
    ],
    exit: ExitCode::usage(),
  }
}
