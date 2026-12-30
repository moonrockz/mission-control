// Filterable reverse-chronological Journal tab for `Delivery > Campaigns` (Phase 2 / D11).
// Derived purely from HEAD-SHA-cached `git log -p -- items/` (redaction-safe).

///|
fn journal_view(
  c : CampaignsState,
  detail : @camp.CampaignDetail,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let events = detail.history.events
  let q = c.journal_search.trim().to_lower()
  let kind_filter = if c.journal_kind_filter.is_empty() {
    "all"
  } else {
    c.journal_kind_filter
  }
  let filtered : Array[@camp.CampaignJournalEvent] = []
  for ev in events {
    let kind_ok = match kind_filter {
      "all" => true
      other => ev.kind == other
    }
    if !kind_ok {
      continue
    }
    if !q.is_empty() {
      let hay = (ev.item_id +
      " " +
      ev.author +
      " " +
      ev.short_sha +
      " " +
      ev.summary).to_lower()
      if !hay.contains(q) {
        continue
      }
    }
    filtered.push(ev)
  }
  let pills : Array[(String, String)] = [
    ("all", "All (\{events.length()})"),
    ("triage_changed", "Triage"),
    ("state_changed", "State"),
    ("created", "Created"),
    ("evidence_updated", "Evidence"),
  ]
  let filter_btns = pills
    .iter()
    .map(pair => {
      let (key, label) = pair
      let active = kind_filter == key
      @html.button(
        type_="button",
        class=if active { "mc-camp-pill active" } else { "mc-camp-pill" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit_camp(emit, JournalFilterChosen(key)),
        label,
      )
    })
    .collect()
  let rows = filtered
    .iter()
    .map(ev => {
      let when_lbl = if ev.committed_at.length() >= 16 {
        ev.committed_at[:10].to_owned() +
        " " +
        ev.committed_at[11:16].to_owned()
      } else {
        ev.committed_at
      }
      let kind_lbl = match ev.kind {
        "created" => "Created"
        "triage_changed" => "Triage"
        "state_changed" => "State"
        "evidence_updated" => "Evidence"
        other => other
      }
      @html.tr([
        @html.td(class="mc-camp-num", when_lbl),
        @html.td(class="mc-camp-mono", ev.short_sha),
        @html.td([
          @html.button(
            type_="button",
            class="mc-camp-ctx-chip",
            on_click=emit_camp(emit, JumpToItemInRegister(ev.item_id)),
            ev.item_id,
          ),
          if ev.redacted {
            @html.span(class="mc-camp-chip mc-camp-chip-redacted", "REDACTED")
          } else {
            @html.nothing
          },
        ]),
        @html.td([
          @html.span(class="mc-camp-chip", kind_lbl),
          @html.text(" " + ev.summary),
        ]),
        @html.td(class="mc-camp-muted", ev.author),
      ])
    })
    .collect()
  @html.div(class="mc-camp-journal", [
    @html.div(class="mc-camp-toolbar", [
      @html.div(
        class="mc-camp-pills",
        attrs=@html.Attrs::build()
          .role("group")
          .aria_label("Journal event filter"),
        filter_btns,
      ),
      @html.div(class="mc-camp-controls", [
        @html.input(
          input_type=Search,
          class="mc-camp-search",
          value=c.journal_search,
          placeholder="Filter item ID, author, commit…",
          attrs=@html.Attrs::build().aria_label("Search journal events"),
          on_input=@cmd.Emit(v => emit_camp(emit, JournalSearchTyped(v))),
        ),
      ]),
    ]),
    @html.div(class="mc-camp-table-wrap", [
      @html.table(class="mc-camp-table", [
        @html.thead([
          @html.tr([
            @html.th("When"),
            @html.th("Commit"),
            @html.th("Item"),
            @html.th("Transition"),
            @html.th("Actor"),
          ]),
        ]),
        @html.tbody(
          if rows.is_empty() {
            [
              @html.tr([
                @html.td(
                  colspan=5,
                  class="mc-camp-empty-row",
                  "No git history events recorded for items/ matching this filter.",
                ),
              ]),
            ]
          } else {
            rows
          },
        ),
      ]),
    ]),
  ])
}
