///|
fn process_time(duration : @app.DiagnosticDuration) -> String {
  let ms = duration.to_int()
  let seconds = ms / 1000
  if ms < 1000 {
    "\{ms} ms"
  } else if seconds < 60 {
    "\{seconds}s"
  } else if seconds < 3600 {
    "\{seconds / 60}m \{seconds % 60}s"
  } else {
    "\{seconds / 3600}h \{seconds / 60 % 60}m"
  }
}

///|
fn process_status(state : @app.ProcessState) -> String {
  match state {
    Idle => "Idle"
    Starting => "Starting"
    Ready => "Ready"
    Busy => "Busy"
    Backoff => "Backoff"
    Escalated => "Restart limit reached"
    IdleRetiring => "Retiring"
    ShuttingDown => "Shutting down"
    Stopped => "Stopped"
    Running => "Running"
    Unknown => "Unknown"
  }
}

///|
fn pool_summary(pool : @app.PoolActivity?) -> @html.Html {
  guard pool is Some(p) else {
    return @html.span("Analysis runs in this server process.")
  }
  let sizing = match p.mode {
    Fixed => "Fixed (\{p.members})"
    Elastic => "Elastic (\{p.minimum}–\{p.maximum}), \{p.members} active"
  }
  let stats = [
    sizing,
    "\{p.live} live",
    "\{p.ready} ready",
    "\{p.busy} busy",
    "\{p.retiring} retiring",
    "\{p.queued} queued",
  ]
  if p.admission is Some(a) {
    stats.push("\{a.blocked} blocked")
    stats.push("\{a.refused} refused")
    stats.push("\{a.expired} expired")
  }
  if p.revision is Some(revision) {
    stats.push("Revision \{revision}")
  }
  @html.div(class="mc-process-summary", stats.map(text => @html.span(text)))
}

///|
fn process_row(row : @app.ProcessRow) -> @html.Html {
  let role = match row.role {
    AnalysisWorker => "Analysis worker"
    ClaudeCode => "Claude Code"
    Codex => "Codex"
  }
  let runtime = match row.target {
    Native => "Native"
    Wasm => "Wasm"
    External => "External CLI"
    Unknown => "Runtime unknown"
  }
  let identity = match row.slot {
    Some(id) => "Slot \{id} / \{runtime}"
    None => runtime
  }
  let (state, color) = match row.state {
    Escalated => (process_status(row.state), "mc-process-fault")
    Backoff => (process_status(row.state), "mc-process-wait")
    Ready | Busy | Running => (process_status(row.state), "mc-process-live")
    _ => (process_status(row.state), "")
  }
  let timing = match (row.state, row.countdown, row.since_activity) {
    (Ready, Some(left), _) => "Retires in \{process_time(left)}"
    (Backoff, Some(left), _) if left.to_int() > 0 =>
      "Retry in \{process_time(left)}"
    (Escalated, Some(left), _) if left.to_int() > 0 =>
      "Eligible in \{process_time(left)}"
    (Backoff | Escalated, Some(_), _) => "Awaiting demand"
    (_, _, Some(since)) => "Changed \{process_time(since)} ago"
    _ => ""
  }
  let work = match row.work {
    Some(call) => {
      let priority = match call.priority {
        Interactive => "Interactive"
        Batch => "Batch"
      }
      @html.div([
        @html.span(class="mc-process-operation", call.operation.as_str()),
        @html.span(
          class="mc-process-detail",
          "\{priority} / Workspace \{call.workspace.as_str()} / \{process_time(call.elapsed)}",
        ),
      ])
    }
    None =>
      @html.span(
        match row.state {
          Running => "Agent turn"
          Starting => "Starting analysis"
          Escalated => "Check server logs"
          Busy => "Operation unavailable"
          _ => "No active call"
        },
      )
  }
  let process = match row.child {
    None => @html.span("No live PID")
    Some(child) =>
      @html.div([
        @html.span(class="mc-process-pid", "PID \{child.pid}"),
        @html.span(
          class="mc-process-detail",
          "Up \{process_time(child.uptime)}",
        ),
      ])
  }
  let counts = if row.role is AnalysisWorker {
    @html.div([
      @html.span("\{row.queued} queued"),
      @html.span(
        class="mc-process-detail",
        if row.restarts == 1U {
          "1 restart"
        } else {
          "\{row.restarts} restarts"
        },
      ),
    ])
  } else {
    @html.nothing
  }
  let resources = match row.child {
    Some({ rss_bytes: Some(_), .. } | { cpu_tenths: Some(_), .. } as c) => {
      let rss = c.rss_bytes
        .map(b => "\{b / 1048576UL} MiB RSS")
        .unwrap_or("RSS unavailable")
      let cpu = c.cpu_tenths
        .map(t => "\{t / 10U}.\{t % 10U}% CPU")
        .unwrap_or("CPU unavailable")
      @html.span(class="mc-process-detail", "\{rss} / \{cpu}")
    }
    _ => @html.nothing
  }
  @html.div(
    class="mc-process-row",
    attrs=@html.Attrs::build().role("listitem"),
    [
      @html.div([
        @html.strong(role),
        @html.span(class="mc-process-detail", identity),
      ]),
      @html.div([
        @html.strong(class=color, state),
        @html.span(class="mc-process-detail", timing),
      ]),
      @html.div([process, resources]),
      @html.div([work]),
      counts,
    ],
  )
}

///|
fn process_panel(watch : @state.ProcessWatch) -> @html.Html {
  let body : @html.Html = match watch {
    Off => @html.span("Connect to Mission Control to inspect processes.")
    Draining | Cooling | Reading(None) =>
      @ui.loading_inline("Reading supervised processes…")
    Unavailable =>
      @html.span("Process data unavailable. Select Refresh to try again.")
    Sample(sample) | Reading(Some(sample)) =>
      @html.div([
        pool_summary(sample.pool),
        if sample.rows.is_empty() {
          @html.nothing
        } else {
          @html.div(
            attrs=@html.Attrs::build()
              .role("list")
              .aria_label("Supervised processes and analysis slots"),
            sample.rows.iter().map(process_row).to_array(),
          )
        },
        if sample.omitted > 0U {
          @html.span(
            class="mc-process-detail",
            "\{sample.omitted} more provider processes",
          )
        } else {
          @html.nothing
        },
      ])
  }
  @html.section(
    id="mc-activity-processes",
    class="mc-processes",
    attrs=@html.Attrs::build()
      .tabindex(0)
      .aria_label("Processes on this server")
      .aria_live("off"),
    [
      @html.div(class="mc-activity-section-head", [
        @html.strong("Processes on this server"),
        if watch is (Sample(_) | Reading(Some(_))) {
          @html.span(class="mc-process-detail", "Updates every 2.5 seconds")
        } else {
          @html.nothing
        },
      ]),
      body,
    ],
  )
}
