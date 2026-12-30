// Health tab for `Delivery > Campaigns` (Phase 3):
// - Strictly excludes superseded items from closures & velocity
// - Blocks forecast theater until >= 30 real closures
// - Displays per-kind post-deploy verification coverage (D17)
// - Displays D8 Architect `repo × kind` readiness matrix
// - Provides 1-click redaction-safe Briefing Export (Slack JSON & Markdown, IDs & counts only)

///|
fn health_view(
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let h = detail.health
  let briefing = @camp.build_campaign_briefing(detail)
  let slack_json = @camp.format_briefing_slack_json(briefing)
  let md_text = @camp.format_briefing_markdown(briefing)
  let closure_pct = if h.active_total > 0 {
    h.real_closures * 100 / h.active_total
  } else {
    0
  }
  let verify_pct = if h.real_closures > 0 {
    h.verified_closures * 100 / h.real_closures
  } else {
    0
  }
  let kind_rows = h.by_kind
    .iter()
    .map(row => {
      @html.tr([
        @html.td(class="mc-camp-mono", row.kind),
        @html.td(class="mc-camp-num", "\{row.total}"),
        @html.td(class="mc-camp-num", "\{row.closed}"),
        @html.td(class="mc-camp-num", "\{row.verified}"),
        @html.td(class="mc-camp-muted", row.verification_policy),
      ])
    })
    .collect()
  let matrix_rows = h.repo_kind_matrix
    .iter()
    .map(cell => {
      @html.tr([
        @html.td(class="mc-camp-mono", cell.repo),
        @html.td(class="mc-camp-mono", cell.kind),
        @html.td(class="mc-camp-num", "\{cell.open_count}"),
        @html.td(class="mc-camp-num", "\{cell.closed_count}"),
        @html.td(class="mc-camp-num", "\{cell.verified_count}"),
      ])
    })
    .collect()
  @html.div(class="mc-camp-health", [
    @html.div(class="mc-camp-health-head", [
      @html.div([
        @html.h2(class="mc-camp-ov-title", "Campaign Health & Verification"),
        @html.p(
          class="mc-camp-muted",
          "Excluding \{h.superseded_excluded} superseded items from closures, velocity, and verification rates.",
        ),
      ]),
      @html.div(class="mc-camp-health-export", [
        @html.button(
          type_="button",
          id="mc-camp-copy-slack-briefing",
          class="mc-camp-btn",
          on_click=emit_camp(
            emit,
            CopyCommitmentText(slack_json, "mc-camp-copy-slack-briefing"),
          ),
          "Copy Slack JSON (IDs only)",
        ),
        @html.button(
          type_="button",
          id="mc-camp-copy-md-briefing",
          class="mc-camp-btn",
          on_click=emit_camp(
            emit,
            CopyCommitmentText(md_text, "mc-camp-copy-md-briefing"),
          ),
          "Copy Markdown Briefing",
        ),
      ]),
    ]),
    @html.div(class="mc-camp-health-kpis", [
      @html.div(class="mc-camp-health-stat", [
        @html.span(class="mc-camp-ov-kpi-num", "\{h.active_total}"),
        @html.span(
          class="mc-camp-ov-kpi-lbl",
          "Active items (\{h.open_active} open)",
        ),
      ]),
      @html.div(class="mc-camp-health-stat", [
        @html.span(
          class="mc-camp-ov-kpi-num",
          "\{h.real_closures} (\{closure_pct}%)",
        ),
        @html.span(
          class="mc-camp-ov-kpi-lbl",
          "Real closures (superseded excluded)",
        ),
      ]),
      @html.div(class="mc-camp-health-stat", [
        @html.span(
          class="mc-camp-ov-kpi-num",
          "\{h.verified_closures} (\{verify_pct}%)",
        ),
        @html.span(class="mc-camp-ov-kpi-lbl", "Post-deploy verified"),
      ]),
      @html.div(class="mc-camp-health-stat", [
        @html.span(
          class="mc-camp-ov-kpi-num",
          "\{h.aging_ok} / \{h.aging_amber} / \{h.aging_red}",
        ),
        @html.span(
          class="mc-camp-ov-kpi-lbl",
          "Open aging: Healthy / Stale / Overdue",
        ),
      ]),
    ]),
    @html.div(
      class=if h.forecast_eligible {
        "mc-camp-banner mc-camp-banner-ok"
      } else {
        "mc-camp-health-gate"
      },
      attrs=@html.Attrs::build().role("status"),
      [
        @html.strong(
          if h.forecast_eligible {
            "Forecast Ready: "
          } else {
            "Forecast Gate: "
          },
        ),
        @html.text(h.forecast_message),
      ],
    ),
    @html.section(class="mc-camp-comm-section", [
      @html.h3(
        class="mc-camp-ov-title",
        "Per-Kind Closure & Verification Policy (D17)",
      ),
      @html.div(class="mc-camp-table-wrap", [
        @html.table(class="mc-camp-table", [
          @html.thead([
            @html.tr([
              @html.th("Kind"),
              @html.th("Active"),
              @html.th("Closed"),
              @html.th("Verified"),
              @html.th("Required Verification Policy"),
            ]),
          ]),
          @html.tbody(
            if kind_rows.is_empty() {
              [
                @html.tr([
                  @html.td(
                    colspan=5,
                    class="mc-camp-empty-row",
                    "No active items in this campaign.",
                  ),
                ]),
              ]
            } else {
              kind_rows
            },
          ),
        ]),
      ]),
    ]),
    if !matrix_rows.is_empty() {
      @html.section(class="mc-camp-comm-section", [
        @html.h3(class="mc-camp-ov-title", "Repo × Kind Readiness Matrix (D8)"),
        @html.div(class="mc-camp-table-wrap", [
          @html.table(class="mc-camp-table", [
            @html.thead([
              @html.tr([
                @html.th("Repo"),
                @html.th("Kind"),
                @html.th("Open"),
                @html.th("Closed"),
                @html.th("Verified"),
              ]),
            ]),
            @html.tbody(matrix_rows),
          ]),
        ]),
      ])
    } else {
      @html.nothing
    },
  ])
}
