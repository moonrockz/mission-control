// Imperative shell orchestration for hosted agent MCP attachment, connected-only
// managed-allowlist fallback, ephemeral `0600` MCP config files, unregistered
// workspace handling, DiagnosticNotice routing, and the Hosted Non-MCP batched
// JSON tool-call bridge over stdin + `--resume` (SEC-1, CFG-1, BRG-1).

///|
/// Buffering state for live `TextDelta` chunks during one Hosted Non-MCP bridge
/// round: leading `{` JSON payloads are held so raw bridge envelopes never leak
/// into the UI transcript, while prose streams immediately.
priv enum RoundTextMode {
  Undecided
  BufferingJson
  StreamingProse
}

///|
fn AgentService::emit_diagnostic(
  self : AgentService,
  name : String,
  summary : String,
) -> Unit {
  if self.record_diagnostic_cb.val is Some(cb) {
    cb(name, summary)
  }
}

///|
fn provider_cache_fingerprint(provider : ProbedBuiltInProvider) -> String {
  let (version, exe) = match provider.availability {
    Available(version~, executable~, ..) => (version, executable.as_string())
    _ => ("", "")
  }
  let extra_args : ReadOnlyArray[String] = match
    (provider.claude_config, provider.codex_config) {
    (Some(c), _) => c.extra_args()
    (_, Some(x)) => x.extra_args()
    _ => []
  }
  let args_json = Json::array(extra_args.iter().map(Json::string).collect()).stringify()
  "\{provider.id}|\{version}|\{exe}|\{args_json}"
}

///|
fn provider_supports_isolated_mcp(
  avail : @agent_common.ProviderAvailability,
) -> Bool {
  match avail {
    Available(supports_isolated_mcp~, ..) => supports_isolated_mcp
    _ => false
  }
}

///|
fn combine_round_usage(
  acc : @agents_core.Usage?,
  next : @agents_core.Usage?,
) -> @agents_core.Usage? {
  match (acc, next) {
    (None, u) => u
    (Some(a), None) => Some(a)
    (Some(a), Some(b)) =>
      match b.scope() {
        CumulativeSessionSnapshot => Some(b)
        TurnDelta => Some(a.add(b))
      }
  }
}

///|
fn try_decode_bridge_envelope(
  outcome : @agents_core.TurnOutcome,
) -> @app.HostedBridgeEnvelope? {
  match outcome.structured_output() {
    Some(json) =>
      match (Some(@json.from_json(json)) catch { _ => None }) {
        Some(env) => return Some(env)
        None => ()
      }
    None => ()
  }
  let trimmed = outcome.answer().trim().to_owned()
  if trimmed.has_prefix("{") && trimmed.has_suffix("}") {
    match (Some(@json.parse(trimmed)) catch { _ => None }) {
      Some(json) =>
        match (Some(@json.from_json(json)) catch { _ => None }) {
          Some(env) => return Some(env)
          None => ()
        }
      None => ()
    }
  }
  None
}

///|
async fn AgentService::run_provider_once(
  self : AgentService,
  provider : ProbedBuiltInProvider,
  env_map : Map[String, String],
  platform : @agent_common.HostPlatform,
  request : @agents_core.TurnRequest,
  orientation : AgentOrientation,
  transport : AgentToolTransport,
  sink : (@agents_core.AgentStreamItem) -> Unit,
  cancel_signal : async () -> Unit,
) -> @agents_core.TurnOutcome {
  let request = request.with_context(
    orientation.packet(request.context(), request.mutation_policy(), transport),
  )
  if self.test_provider_runner.val is Some(fake) {
    return fake(request, sink, cancel_signal)
  }
  try {
    match (provider.claude_config, provider.codex_config) {
      (Some(ccfg), _) => {
        let runner = @agent_claude.ClaudeCliProvider(
          availability=provider.availability,
          config=ccfg,
          env_vars=env_map,
          platform~,
        )
        runner.run_turn_with_cancel(request, sink, cancel_signal~, on_spawn=pid => {
          self.children.register(ClaudeCode, pid, (self.now)())
        })
      }
      (_, Some(xcfg)) => {
        let runner = @agent_codex.CodexCliProvider(
          availability=provider.availability,
          config=xcfg,
          env_vars=env_map,
          platform~,
        )
        runner.run_turn_with_cancel(request, sink, cancel_signal~, on_spawn=pid => {
          self.children.register(Codex, pid, (self.now)())
        })
      }
      _ =>
        @agents_core.TurnOutcome(
          status=Failed("Provider '\{provider.id}' is not available."),
        )
    }
  } catch {
    err =>
      @agents_core.TurnOutcome(
        status=Failed("Agent runner failed: \{reason_of(err)}"),
      )
  }
}

///|
/// Executes one tool call inside the Hosted Non-MCP bridge using the exact same
/// `HostedCaller` policy, `WorkspaceRef` binding, and `App::call` dispatch path
/// as `/api/tools/call` (SEC-1, BRG-1).
async fn AgentService::execute_bridge_tool_call(
  self : AgentService,
  workspace : @app.WorkspaceRef,
  policy_dto : @app.AgentMutationPolicyDto,
  tool_id : String,
  arguments_json : String,
) -> Result[Json, @app.ToolError] {
  let args_json = match @core.parse_hosted_bridge_call_args(arguments_json) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let caller : @core.ToolCallerSurface = HostedCaller(
    bound_workspace=workspace,
    max_effect=@core.hosted_max_effect_for_policy(policy_dto),
  )
  let req : @app.ToolCallRequest = {
    tool: tool_id,
    arguments: args_json,
    allow_writes: policy_dto == WorkspaceWrite,
    workspace: None,
  }
  let prepared = match @core.prepare_tool_call(caller, req) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  guard self.call_tool_cb.val is Some(call_fn) else {
    return Err(
      @app.ToolError(InternalError, "In-process tool dispatcher unavailable."),
    )
  }
  try call_fn(prepared.command_name, prepared.wire_request) catch {
    Refusal(text) | AgentOwnedByOtherInstance(message=text, ..) =>
      Err(@app.ToolError(Refusal, text))
    BadRequest(text) => Err(@app.ToolError(ValidationError, text))
    UnknownCommand(_) =>
      Err(
        @app.ToolError(UnknownTool, "Unknown tool '\{prepared.command_name}'."),
      )
    error =>
      Err(
        @app.ToolError(
          InternalError,
          "Tool invocation failed: \{reason_of(error)}",
        ),
      )
  } noraise {
    result => Ok(result)
  }
}

///|
async fn ensure_private_folder(path : String) -> Unit {
  @fs.mkdir(path, permission=0o700, recursive=true) catch {
    err => if !@fs.exists(path) { raise err }
  }
}

///|
/// Runs a hosted agent turn with isolated MCP (when eligible under `Auto` or
/// `Required`), connected-only managed-allowlist fallback via `FallbackAbort`,
/// per-provider/config blocked-probe caching, unregistered-folder handling, and
/// the Hosted Non-MCP batched JSON bridge over stdin and `--resume`.
async fn AgentService::run_hosted_turn_with_tools(
  self : AgentService,
  session_id : String,
  turn_id : @agents_core.TurnId,
  provider : ProbedBuiltInProvider,
  turn_request : @agents_core.TurnRequest,
  orientation : AgentOrientation,
  workspace_ref : @app.WorkspaceRef?,
  mcp_mode : @app.AgentMcpMode,
  active : ActiveAgentTurn,
  env_map : Map[String, String],
  platform : @agent_common.HostPlatform,
  sink : (@agents_core.AgentStreamItem) -> Unit,
  wait_user_cancel : async () -> Unit,
  assist_scratch~ : VerifiedAssistScratch? = None,
  machine~ : &Machine? = None,
) -> @agents_core.TurnOutcome {
  let is_assist_form = turn_request.context().action_id().as_string() ==
    "assist-form"
  let effective_env = match assist_scratch {
    Some(sc) => sc.safe_env_map()
    None => env_map
  }
  if assist_scratch is Some(sc) {
    if machine is Some(m) {
      match reverify_assist_scratch_on_machine(m, sc) {
        Err(msg) => return @agents_core.TurnOutcome(status=Failed(msg))
        Ok(_) => ()
      }
    }
    ensure_private_folder(sc.safe_scratch_dir().to_string()) catch {
      err =>
        return @agents_core.TurnOutcome(
          status=Failed(
            "Could not prepare private Assist form scratch directory: \{reason_of(err)}",
          ),
        )
    }
    ensure_private_folder(sc.safe_tmp_dir().to_string()) catch {
      err =>
        return @agents_core.TurnOutcome(
          status=Failed(
            "Could not prepare private Assist form temp directory: \{reason_of(err)}",
          ),
        )
    }
  }
  // 1. Unregistered folder: never mint a workspace token; record a diagnostic
  // and run without workspace tools under Off/Auto, or fail closed under Required.
  guard workspace_ref is Some(ws) else {
    self.emit_diagnostic(
      "agents_mcp_unregistered_workspace",
      "Hosted session \{session_id} targets an unregistered folder; running without Mission Control workspace tools.",
    )
    if mcp_mode == Required {
      return @agents_core.TurnOutcome(
        status=Failed(
          "MCP mode 'required' refused: session workspace is not a registered Mission Control workspace.",
        ),
      )
    }
    return self.run_provider_once(
      provider,
      effective_env,
      platform,
      turn_request,
      orientation,
      Unattached,
      sink,
      wait_user_cancel,
    )
  }

  let policy_dto = mutation_policy_to_dto(turn_request.mutation_policy())
  let permitted_tools = @core.hosted_permitted_tools(policy_dto)
  let starter_opt = self.mcp_starter.val
  let server_url = self.bound_address.val.val
  let starter_fp = match starter_opt {
    Some(s) => s.program
    None => ""
  }
  let cache_key = "\{provider_cache_fingerprint(provider)}|\{starter_fp}"

  let mcp_runtime_capable = provider.id == "claude" &&
    provider_supports_isolated_mcp(provider.availability) &&
    starter_opt is Some(_) &&
    !server_url.is_empty() &&
    !permitted_tools.is_empty()

  let attempt_mcp = match mcp_mode {
    Off => false
    Required => true
    Auto => mcp_runtime_capable && !self.blocked_mcp_cache.contains(cache_key)
  }

  if mcp_mode == Required && !mcp_runtime_capable {
    return @agents_core.TurnOutcome(
      status=Failed(
        "MCP mode 'required' refused: isolated mission-control MCP is unavailable for provider '\{provider.id}' in this runtime.",
      ),
    )
  }

  // 2. Attempt Isolated MCP Mode (Claude with ephemeral 0600 config + turn token).
  if attempt_mcp {
    guard starter_opt is Some(starter) else {
      return @agents_core.TurnOutcome(
        status=Failed(
          "MCP mode 'required' refused: native CLI executable is unavailable.",
        ),
      )
    }
    let typed_sid = @agents_core.SessionId(session_id) catch {
      _ =>
        return @agents_core.TurnOutcome(
          status=Failed("Invalid session identifier for hosted tool token."),
        )
    }
    let turn_token = self.tool_tokens.val.issue(
      session_id=typed_sid,
      turn_id~,
      workspace=ws,
      mutation_policy=turn_request.mutation_policy(),
    ) catch {
      _ =>
        return @agents_core.TurnOutcome(
          status=Failed("Could not mint turn-scoped hosted tool token."),
        )
    }
    defer self.tool_tokens.val.revoke(turn_token)

    let cfg_path = match assist_scratch {
      Some(sc) => {
        if machine is Some(m) {
          match reverify_assist_scratch_on_machine(m, sc) {
            Err(msg) => return @agents_core.TurnOutcome(status=Failed(msg))
            Ok(_) => ()
          }
        }
        sc
        .safe_scratch_dir()
        .child(
          "mcp-\{session_id}-\{turn_id.as_string()}-\{self.run_nonce}.json",
        )
        .to_string()
      }
      None =>
        self.folder.file(
          "mcp-\{session_id}-\{turn_id.as_string()}-\{self.run_nonce}.json",
        )
    }
    let cfg_json = @core.hosted_mcp_config_json(
      program=starter.program,
      base_args=ReadOnlyArray::from_array(starter.args),
      server_url~,
      policy=policy_dto,
    )
    let wrote_cfg : Bool = try {
      write_private(cfg_path, cfg_json.stringify())
      true
    } catch {
      _ => false
    }
    if !wrote_cfg {
      if mcp_mode == Required {
        return @agents_core.TurnOutcome(
          status=Failed(
            "MCP mode 'required' refused: could not write private MCP config file.",
          ),
        )
      }
    } else {
      defer (remove_made(cfg_path) catch { _ => () })
      let cfg_wd = @agents_core.WorkingDir(cfg_path) catch {
        _ =>
          return @agents_core.TurnOutcome(
            status=Failed("Invalid private MCP config path."),
          )
      }
      let allowed_mcp_tools = @core.hosted_allowed_mcp_tool_names(policy_dto)
      let mcp_req = @agents_core.TurnRequest(
        turn_id=turn_request.turn_id(),
        context=turn_request.context(),
        mutation_policy=turn_request.mutation_policy(),
        working_dir=turn_request.working_dir(),
        model=turn_request.model(),
        effort=turn_request.effort(),
        external_handle=turn_request.external_handle(),
        worktree_binding=turn_request.worktree_binding(),
        mcp_config_path=Some(cfg_wd),
        allowed_mcp_tools~,
        stdin_prompt=if is_assist_form {
          true
        } else {
          turn_request.stdin_prompt()
        },
        isolate_ambient_mcp=turn_request.isolate_ambient_mcp(),
        extra_env=[(@core.hosted_mcp_token_env_var, turn_token.to_text())],
      )
      let mcp_connected : Ref[Bool] = Ref(false)
      let fallback_abort : Ref[Bool] = Ref(false)
      let fallback_cond = @cond_var.Cond()
      let buffered_handle : Ref[@agents_core.ExternalSessionHandle?] = Ref(None)
      let combined_cancel : async () -> Unit = async fn() {
        @async.with_task_group(cg => {
          cg.spawn_bg(no_wait=true, () => {
            wait_user_cancel()
            fallback_cond.broadcast()
          })
          while !active.cancel_requested.val && !fallback_abort.val {
            fallback_cond.wait()
          }
        })
      }
      let mcp_sink : (@agents_core.AgentStreamItem) -> Unit = item => {
        match item {
          McpServerStatusObserved(servers~) =>
            if @core.is_mission_control_mcp_connected(servers) {
              mcp_connected.val = true
              if buffered_handle.val is Some(h) {
                buffered_handle.val = None
                sink(ExternalHandleObserved(h))
              }
            } else {
              fallback_abort.val = true
              fallback_cond.broadcast()
            }
          ExternalHandleObserved(h) =>
            if mcp_connected.val {
              sink(ExternalHandleObserved(h))
            } else if !fallback_abort.val {
              buffered_handle.val = Some(h)
            }
          other => if !fallback_abort.val { sink(other) }
        }
      }
      let mcp_outcome = self.run_provider_once(
        provider,
        effective_env,
        platform,
        mcp_req,
        orientation,
        ManagedMcp,
        mcp_sink,
        combined_cancel,
      )
      if active.cancel_requested.val {
        return mcp_outcome
      }
      if mcp_connected.val {
        if is_assist_form && mcp_outcome.status() == Completed {
          match
            @core.decode_attached_assist_form_answer(
              structured_output=mcp_outcome.structured_output(),
              final_text=mcp_outcome.answer(),
              text_only_provider=!provider.declared_capabilities.structured_output,
            ) {
            Ok(parsed_answer) =>
              return @agents_core.TurnOutcome(
                status=Completed,
                answer="",
                structured_output=Some(parsed_answer.to_json()),
                external_handle=mcp_outcome.external_handle(),
                worktree_binding=mcp_outcome.worktree_binding(),
                effective_working_dir=mcp_outcome.effective_working_dir(),
                usage=mcp_outcome.usage(),
              )
            Err(reason) =>
              return @agents_core.TurnOutcome(
                status=Failed(reason),
                external_handle=mcp_outcome.external_handle(),
                worktree_binding=mcp_outcome.worktree_binding(),
                effective_working_dir=mcp_outcome.effective_working_dir(),
                usage=mcp_outcome.usage(),
              )
          }
        }
        return mcp_outcome
      }
      // MCP did not reach `connected` (empty `mcp_servers: []`, `failed`, or
      // exited without init). Under Required fail closed; under Auto cache and
      // immediately fall back cleanly to Hosted Non-MCP Mode without committing
      // `TurnCancelled` or the aborted external handle!
      if mcp_mode == Required {
        return @agents_core.TurnOutcome(
          status=Failed(
            "MCP mode 'required' refused: mission-control MCP server did not reach connected status.",
          ),
        )
      }
      // Task 3.2 P1 gate: recheck scratch/temp containment right before fallback!
      if (assist_scratch, machine) is (Some(sc), Some(m)) {
        match reverify_assist_scratch_on_machine(m, sc) {
          Err(msg) => return @agents_core.TurnOutcome(status=Failed(msg))
          Ok(_) => ()
        }
      }
      self.blocked_mcp_cache[cache_key] = true
      self.emit_diagnostic(
        "agents_mcp_fallback",
        "mission-control MCP server did not reach connected status for provider '\{provider.id}'; falling back to Hosted Non-MCP Mode.",
      )
    }
  }

  // 3. Hosted Non-MCP Batched JSON Bridge Mode (`Off`, Codex, wasm, cached
  // blocked, or `Auto` fallback).
  if permitted_tools.is_empty() {
    return self.run_provider_once(
      provider,
      effective_env,
      platform,
      turn_request,
      orientation,
      Unattached,
      sink,
      wait_user_cancel,
    )
  }

  let action_schema = turn_request.context().output_schema()
  let mut bridge_handle = turn_request.external_handle()
  let mut bridge_worktree = turn_request.worktree_binding()
  let mut total_usage : @agents_core.Usage? = None
  let mut next_prompt = if is_assist_form {
    @core.format_assist_form_bridge_catalog_prompt(
      turn_request.context().prompt().as_string(),
      permitted_tools,
    )
  } else {
    @core.format_hosted_tool_catalog_prompt(
      turn_request.context().prompt().as_string(),
      permitted_tools,
      action_output_schema=action_schema,
    )
  }

  for round = 1; round <= @core.hosted_bridge_max_rounds; round = round + 1 {
    if active.cancel_requested.val {
      return @agents_core.TurnOutcome(
        status=Cancelled,
        external_handle=bridge_handle,
        worktree_binding=bridge_worktree,
        usage=total_usage,
      )
    }
    let prompt_text = @agents_core.PromptText(next_prompt) catch {
      _ => turn_request.context().prompt()
    }
    let bridge_schema = @core.build_hosted_bridge_schema(
      permitted_tools,
      round~,
    )
    let round_ctx = @agents_core.ContextPacket(
      action_id=turn_request.context().action_id(),
      target=turn_request.context().target(),
      prompt=prompt_text,
      system_context=turn_request.context().system_context(),
      output_schema=Some(bridge_schema),
      omitted_sections=turn_request.context().omitted_sections(),
    )
    let round_req = @agents_core.TurnRequest(
      turn_id=turn_request.turn_id(),
      context=round_ctx,
      mutation_policy=turn_request.mutation_policy(),
      working_dir=turn_request.working_dir(),
      model=turn_request.model(),
      effort=turn_request.effort(),
      external_handle=bridge_handle,
      worktree_binding=bridge_worktree,
      stdin_prompt=true,
    )
    // Inspect leading non-whitespace of TextDelta chunks during each bridge
    // round: chunks starting with `{` are buffered so raw JSON bridge envelopes
    // (`{"kind":"tool_calls",...}` / `{"kind":"final",...}`) never leak into
    // the UI transcript, while non-JSON prose streams live immediately.
    let round_text_buf : Array[String] = []
    let round_text_mode : Ref[RoundTextMode] = Ref(Undecided)
    let round_sink : (@agents_core.AgentStreamItem) -> Unit = item => {
      match item {
        TextDelta(chunk) =>
          match round_text_mode.val {
            StreamingProse => sink(TextDelta(chunk))
            BufferingJson => round_text_buf.push(chunk)
            Undecided => {
              round_text_buf.push(chunk)
              let trimmed = chunk.trim_start()
              if !trimmed.is_empty() {
                if trimmed.has_prefix("{") {
                  round_text_mode.val = BufferingJson
                } else {
                  round_text_mode.val = StreamingProse
                  for pending in round_text_buf {
                    sink(TextDelta(pending))
                  }
                  round_text_buf.clear()
                }
              }
            }
          }
        ExternalHandleObserved(h) => {
          bridge_handle = Some(h)
          sink(item)
        }
        WorktreeObserved(b) => {
          bridge_worktree = Some(b)
          sink(item)
        }
        other => sink(other)
      }
    }
    let outcome = self.run_provider_once(
      provider,
      effective_env,
      platform,
      round_req,
      orientation,
      HostedCatalog,
      round_sink,
      wait_user_cancel,
    )
    total_usage = combine_round_usage(total_usage, outcome.usage())
    if outcome.external_handle() is Some(h) {
      bridge_handle = Some(h)
    }
    if outcome.worktree_binding() is Some(b) {
      bridge_worktree = Some(b)
    }
    if active.cancel_requested.val || outcome.status() != Completed {
      return @agents_core.TurnOutcome(
        status=outcome.status(),
        answer=outcome.answer(),
        structured_output=outcome.structured_output(),
        external_handle=bridge_handle,
        worktree_binding=bridge_worktree,
        effective_working_dir=outcome.effective_working_dir(),
        usage=total_usage,
      )
    }
    // Task 3.3 P1 gate: for `AssistForm`, strictly validate the raw 4-field
    // bridge envelope BEFORE `try_decode_bridge_envelope` or conversion to
    // `TurnOutcome`. Never fall back to bare JSON, dual-channel, or text replies.
    if is_assist_form {
      match
        @core.decode_strict_assist_form_bridge_turn(
          structured_output=outcome.structured_output(),
          answer_text=outcome.answer(),
        ) {
        Err(reason) =>
          return @agents_core.TurnOutcome(
            status=Failed(reason),
            external_handle=bridge_handle,
            worktree_binding=bridge_worktree,
            effective_working_dir=outcome.effective_working_dir(),
            usage=total_usage,
          )
        Ok(BridgeFinalAnswer(answer)) =>
          return @agents_core.TurnOutcome(
            status=Completed,
            answer="",
            structured_output=Some(answer.to_json()),
            external_handle=bridge_handle,
            worktree_binding=bridge_worktree,
            effective_working_dir=outcome.effective_working_dir(),
            usage=total_usage,
          )
        Ok(BridgeToolCalls(calls)) => {
          if round >= @core.hosted_bridge_max_rounds {
            break
          }
          let round_results : Array[(String, Result[Json, @app.ToolError])] = []
          for idx = 0; idx < calls.length(); idx = idx + 1 {
            if active.cancel_requested.val {
              return @agents_core.TurnOutcome(
                status=Cancelled,
                external_handle=bridge_handle,
                worktree_binding=bridge_worktree,
                usage=total_usage,
              )
            }
            let call = calls[idx]
            if idx >= @core.hosted_bridge_max_calls_per_round {
              let err = @app.ToolError(
                PolicyDenied,
                "Exceeded maximum \{@core.hosted_bridge_max_calls_per_round} tool calls in one bridge round.",
              )
              sink(
                ToolActivity(name=call.tool, status=Failed, detail=err.message),
              )
              round_results.push((call.tool, Err(err)))
              continue
            }
            sink(
              ToolActivity(
                name=call.tool,
                status=Invoked,
                detail=call.arguments_json,
              ),
            )
            let res = self.execute_bridge_tool_call(
              ws,
              policy_dto,
              call.tool,
              call.arguments_json,
            )
            match res {
              Ok(payload) =>
                sink(
                  ToolActivity(
                    name=call.tool,
                    status=Completed,
                    detail=payload.stringify(),
                  ),
                )
              Err(err) =>
                sink(
                  ToolActivity(
                    name=call.tool,
                    status=Failed,
                    detail="[\{err.code.wire_name()}] \{err.message}",
                  ),
                )
            }
            round_results.push((call.tool, res))
          }
          next_prompt = @core.format_hosted_bridge_round_results(
            round,
            ReadOnlyArray::from_array(round_results),
          )
          continue
        }
      }
    }
    let env = match try_decode_bridge_envelope(outcome) {
      Some(e) => e
      None => {
        // Non-bridge direct reply (e.g., plain text or direct authoring JSON):
        // replay any buffered text deltas cleanly into the stream.
        for chunk in round_text_buf {
          sink(TextDelta(chunk))
        }
        return @agents_core.TurnOutcome(
          status=Completed,
          answer=outcome.answer(),
          structured_output=outcome.structured_output(),
          external_handle=bridge_handle,
          worktree_binding=bridge_worktree,
          effective_working_dir=outcome.effective_working_dir(),
          usage=total_usage,
        )
      }
    }
    if env.kind == Final {
      let final_answer = env.final_answer.unwrap_or("")
      let final_structured : Json? = match env.final_structured_json {
        Some(raw) if !raw.trim().is_empty() =>
          Some(@json.parse(raw)) catch {
            _ => None
          }
        _ => None
      }
      if !final_answer.is_empty() {
        sink(TextDelta(final_answer))
      }
      return @agents_core.TurnOutcome(
        status=Completed,
        answer=final_answer,
        structured_output=final_structured,
        external_handle=bridge_handle,
        worktree_binding=bridge_worktree,
        effective_working_dir=outcome.effective_working_dir(),
        usage=total_usage,
      )
    }
    if round >= @core.hosted_bridge_max_rounds {
      break
    }
    // `env.kind == ToolCalls` on rounds 1..3: execute up to 8 calls in-process.
    let round_results : Array[(String, Result[Json, @app.ToolError])] = []
    for idx = 0; idx < env.calls.length(); idx = idx + 1 {
      if active.cancel_requested.val {
        return @agents_core.TurnOutcome(
          status=Cancelled,
          external_handle=bridge_handle,
          worktree_binding=bridge_worktree,
          usage=total_usage,
        )
      }
      let call = env.calls[idx]
      if idx >= @core.hosted_bridge_max_calls_per_round {
        let err = @app.ToolError(
          PolicyDenied,
          "Exceeded maximum \{@core.hosted_bridge_max_calls_per_round} tool calls in one bridge round.",
        )
        sink(ToolActivity(name=call.tool, status=Failed, detail=err.message))
        round_results.push((call.tool, Err(err)))
        continue
      }
      sink(
        ToolActivity(name=call.tool, status=Invoked, detail=call.arguments_json),
      )
      let res = self.execute_bridge_tool_call(
        ws,
        policy_dto,
        call.tool,
        call.arguments_json,
      )
      match res {
        Ok(payload) =>
          sink(
            ToolActivity(
              name=call.tool,
              status=Completed,
              detail=payload.stringify(),
            ),
          )
        Err(err) =>
          sink(
            ToolActivity(
              name=call.tool,
              status=Failed,
              detail="[\{err.code.wire_name()}] \{err.message}",
            ),
          )
      }
      round_results.push((call.tool, res))
    }
    next_prompt = @core.format_hosted_bridge_round_results(
      round,
      ReadOnlyArray::from_array(round_results),
    )
  }

  @agents_core.TurnOutcome(
    status=Failed(
      "Hosted Non-MCP bridge exhausted maximum rounds without final answer.",
    ),
    external_handle=bridge_handle,
    worktree_binding=bridge_worktree,
    usage=total_usage,
  )
}
