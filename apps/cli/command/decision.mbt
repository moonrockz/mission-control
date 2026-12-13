// Deterministic Rego delivery decision evaluation and replay CLI commands:
// `mission-control decision evaluate` and `mission-control decision replay`
// (Wave 7 Task 2.2, DEC-2 / DEC-3 / F9 / F10).

///|
async fn read_policy_override(
  host : Host,
  format : @request.OutputFormat,
  policy_path : String?,
) -> Result[String?, String] noraise {
  match policy_path {
    None => Ok(None)
    Some(raw) => {
      let paths = kb_paths(host, format) catch {
        Stop(msg) | Failure(msg) | FailureAt(msg, _) => return Err(msg)
      }
      let resolved = paths.resolve(raw) catch {
        Stop(msg) | Failure(msg) | FailureAt(msg, _) => return Err(msg)
      }
      let res = read_file(host, paths, resolved) catch {
        err => Err(err.to_string())
      }
      match res {
        Ok(text) => Ok(Some(text))
        Err(reason) => Err("failed to read policy file `\{raw}`: \{reason}")
      }
    }
  }
}

///|
fn format_decision_replay_text(rec : @output.DecisionReplayRecord) -> String {
  let lines : Array[String] = []
  let header_item = match rec.item_slug {
    Some(slug) => " · item \{slug}"
    None => ""
  }
  let verdict = if rec.evidence.allow { "ALLOW" } else { "HOLD" }
  lines.push(
    "Decision \{verdict}\{header_item} · replay \{rec.verification.label()}",
  )
  lines.push(
    "  Policy: \{rec.evidence.policy_id} (\{rec.evidence.policy_digest})",
  )
  lines.push("  Input:  \{rec.evidence.input_digest}")
  lines.push("  Mandatory checks:")
  for chk in rec.evidence.mandatory_checks {
    let mark = if chk.passed { "PASS" } else { "FAIL" }
    lines.push("    [\{mark}] \{chk.name}: \{chk.detail}")
  }
  if !rec.evidence.advisory_checks.is_empty() {
    lines.push("  Advisory checks (non-blocking):")
    for chk in rec.evidence.advisory_checks {
      let mark = if chk.passed { "NOTE" } else { "OK" }
      lines.push("    [\{mark}] \{chk.name}: \{chk.detail}")
    }
  }
  if !rec.evidence.blocking_reasons.is_empty() {
    lines.push("  Blocking reasons:")
    for r in rec.evidence.blocking_reasons {
      lines.push("    - \{r}")
    }
  }
  match rec.verification {
    Verified => ()
    PolicyVersionMismatch(recorded~, current~) =>
      lines.push(
        "  Drift: policy_digest mismatch (recorded \{recorded}, current \{current})",
      )
    InputDigestMismatch(recorded~, computed~) =>
      lines.push(
        "  Drift: input_digest mismatch (recorded \{recorded}, computed \{computed})",
      )
    VerdictDrift(details~) => {
      lines.push("  Drift: recomputed verdict differs from recorded:")
      for d in details {
        lines.push("    - \{d}")
      }
    }
  }
  lines.join("\n")
}

///|
fn parse_single_recorded_json(
  raw : String,
) -> Result[(String?, @app.DecisionReplayEvidence), String] {
  if (try @output.Line::parse(raw) catch {
      _ => None
    } noraise {
      line => Some(line)
    })
    is Some(line) &&
    line.record() is DecisionReplay(rec) {
    return Ok((rec.item_slug, rec.evidence))
  }
  let parsed = @json.parse(raw) catch {
    err => return Err("failed to parse replay input JSON: \{err}")
  }
  match parsed {
    Object(obj) =>
      match obj.get("decision.replay") {
        Some(inner) => {
          let item_slug : String? = match inner {
            Object(io) =>
              match io.get("item_slug") {
                Some(String(s)) => Some(s)
                _ => None
              }
            _ => None
          }
          let ev : @app.DecisionReplayEvidence = @json.from_json(inner) catch {
            err => return Err("invalid `decision.replay` payload: \{err}")
          }
          Ok((item_slug, ev))
        }
        None => {
          let ev : @app.DecisionReplayEvidence = @json.from_json(parsed) catch {
            err => return Err("invalid `DecisionReplayEvidence` JSON: \{err}")
          }
          Ok((None, ev))
        }
      }
    _ =>
      Err("replay input must be a JSON object or `decision.replay` JSONL line.")
  }
}

///|
fn parse_recorded_decisions_from_stdin(
  raw : String,
) -> Result[Array[(String?, @app.DecisionReplayEvidence)], String] {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return Err(
      "stdin is empty; provide one or more `decision.replay` JSONL lines or a `DecisionReplayEvidence` JSON object.",
    )
  }
  let lines : Array[String] = trimmed
    .split("\n")
    .map(s => s.to_owned().trim().to_owned())
    .filter(s => !s.is_empty())
    .collect()
  // Try multi-line JSONL first (e.g., piped directly from `decision evaluate --workspace ... --format jsonl`).
  if lines.length() > 1 {
    let out : Array[(String?, @app.DecisionReplayEvidence)] = []
    let mut all_lines_ok = true
    for line in lines {
      match parse_single_recorded_json(line) {
        Ok(pair) => out.push(pair)
        Err(_) => {
          all_lines_ok = false
          break
        }
      }
    }
    if all_lines_ok {
      return Ok(out)
    }
  }
  // Single line JSONL or pretty-printed multi-line JSON object.
  match parse_single_recorded_json(trimmed) {
    Ok(pair) => Ok([pair])
    Err(reason) => Err(reason)
  }
}

///|
/// `mission-control decision evaluate (--workspace REF [--item SLUG] [--instance NAME] | --stdin [--policy PATH]) [--format text|jsonl]`.
async fn decision_evaluate(
  host : Host,
  req : @request.DecisionEvaluateRequest,
) -> Outcome raise @request.UsageError {
  match req.source {
    WorkspaceSource(workspace_ref~, item~, instance~) => {
      let command = ProjectCommand::of(host, { instance, format: req.format, })
      let server = command.server() catch {
        failure => return command.launch_failure(failure)
      }
      let resolved = resolve_tool_workspace_ref(
        host,
        server,
        Some(workspace_ref),
      ) catch {
        failure => return command.launch_failure(failure)
      }
      let ws_ref = match resolved {
        Ok(Some(ws)) => ws
        Ok(None) =>
          return command.writer.fail(
            "decision evaluate: workspace `\{workspace_ref}` was not found on this instance.",
          )
        Err(reason) =>
          return command.writer.fail("decision evaluate: \{reason}")
      }
      let report = host.call(server, @app.read_workspace_decision, ws_ref) catch {
        failure => return command.launch_failure(failure)
      }
      match item {
        Some(slug) => {
          let found = report.items
            .iter()
            .find_first(i => i.slug == slug || i.item_id == slug)
          guard found is Some(matched) else {
            return command.writer.fail(
              "decision evaluate: intent item `\{slug}` was not found in workspace `\{workspace_ref}`.",
            )
          }
          let verification = @core.verify_decision_replay(matched.replay)
          let rec : @output.DecisionReplayRecord = {
            item_slug: Some(matched.slug),
            verification,
            evidence: matched.replay,
          }
          command.writer.record(
            DecisionReplay(rec),
            format_decision_replay_text(rec),
          )
          command.writer.done(ExitCode::success())
        }
        None => {
          if report.items.is_empty() {
            let verification = @core.verify_decision_replay(
              report.workspace_replay,
            )
            let rec : @output.DecisionReplayRecord = {
              item_slug: None,
              verification,
              evidence: report.workspace_replay,
            }
            command.writer.record(
              DecisionReplay(rec),
              format_decision_replay_text(rec),
            )
          } else {
            for it in report.items {
              let verification = @core.verify_decision_replay(it.replay)
              let rec : @output.DecisionReplayRecord = {
                item_slug: Some(it.slug),
                verification,
                evidence: it.replay,
              }
              command.writer.record(
                DecisionReplay(rec),
                format_decision_replay_text(rec),
              )
            }
          }
          command.writer.done(ExitCode::success())
        }
      }
    }
    StdinInput(policy~) => {
      let out = Writer::new(req.format)
      let policy_override = match
        read_policy_override(host, req.format, policy) {
        Ok(p) => p
        Err(reason) => return out.fail("decision evaluate: \{reason}")
      }
      let raw_stdin = (host.read_stdin)() catch {
        err =>
          return out.fail("decision evaluate: failed to read stdin: \{err}")
      }
      let input_val = @rego_value.Value::from_json_string(raw_stdin) catch {
        err =>
          return out.fail(
            "decision evaluate: invalid JSON input on stdin: \{err}",
          )
      }
      let evaluated = match policy_override {
        Some(src) =>
          @core.evaluate_decision_replay(input_val, policy_source=src)
        None => @core.evaluate_decision_replay(input_val)
      }
      match evaluated {
        Err(reason) => out.fail("decision evaluate: \{reason}")
        Ok(evidence) => {
          let verification = match policy_override {
            Some(src) =>
              @core.verify_decision_replay(evidence, current_policy=src)
            None => @core.verify_decision_replay(evidence)
          }
          let rec : @output.DecisionReplayRecord = {
            item_slug: None,
            verification,
            evidence,
          }
          out.record(DecisionReplay(rec), format_decision_replay_text(rec))
          out.done(ExitCode::success())
        }
      }
    }
  }
}

///|
/// `mission-control decision replay [--policy PATH] [--format text|jsonl]`.
/// Exits `0` on `Verified` and `1` on drift/mismatch (`PolicyVersionMismatch`,
/// `InputDigestMismatch`, `VerdictDrift`).
async fn decision_replay(
  host : Host,
  req : @request.DecisionReplayRequest,
) -> Outcome {
  let out = Writer::new(req.format)
  let policy_override = match
    read_policy_override(host, req.format, req.policy) {
    Ok(p) => p
    Err(reason) => return out.fail("decision replay: \{reason}")
  }
  let raw_stdin = (host.read_stdin)() catch {
    err => return out.fail("decision replay: failed to read stdin: \{err}")
  }
  let recorded_list = match parse_recorded_decisions_from_stdin(raw_stdin) {
    Ok(items) => items
    Err(reason) => return out.fail("decision replay: \{reason}")
  }
  let mut any_drift = false
  for pair in recorded_list {
    let (item_slug, recorded) = pair
    let verification = match policy_override {
      Some(src) => @core.verify_decision_replay(recorded, current_policy=src)
      None => @core.verify_decision_replay(recorded)
    }
    if !(verification is Verified) {
      any_drift = true
    }
    let rec : @output.DecisionReplayRecord = {
      item_slug,
      verification,
      evidence: recorded,
    }
    out.record(DecisionReplay(rec), format_decision_replay_text(rec))
  }
  if any_drift {
    out.done(ExitCode::failure())
  } else {
    out.done(ExitCode::success())
  }
}
