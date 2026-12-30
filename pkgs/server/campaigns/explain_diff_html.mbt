// Pure unified-diff parser, git ref/pathspec validators, O(n) intra-line
// highlight, heuristic risk & blast-radius analyzer, and deterministic
// visual HTML diff synthesizer for `Delivery > Campaigns`.

///|
pub let explain_diff_template_version : String = "explain-diff-v1"

///|
/// Validates a git commit SHA or branch/tag ref strictly so option injection
/// (`-x`, `--output=...`) and range/control smuggling are impossible.
pub fn validate_git_ref(raw : String) -> Bool {
  let s = raw.trim().to_owned()
  let len = s.length()
  if len == 0 || len > 128 {
    return false
  }
  if s.has_prefix("-") ||
    s.has_prefix("/") ||
    s.has_prefix(".") ||
    s.has_suffix("/") ||
    s.has_suffix(".") ||
    s.has_suffix(".lock") ||
    s.contains("..") ||
    s.contains("//") ||
    s.contains("@{") ||
    s.contains("\\") {
    return false
  }
  for ch in s {
    let ok = (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '.' ||
      ch == '_' ||
      ch == '-' ||
      ch == '/'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Validates a relative git pathspec from `hunt.files` (no flags, no `:magic`,
/// no `..`, no absolute paths).
pub fn validate_git_pathspec(raw : String) -> Bool {
  let s = raw.trim().to_owned()
  let len = s.length()
  if len == 0 || len > 256 {
    return false
  }
  if s.has_prefix("-") ||
    s.has_prefix("/") ||
    s.has_prefix(":") ||
    s.contains("..") ||
    s.contains("\\") {
    return false
  }
  for ch in s {
    let code = ch.to_int()
    if code < 32 || code == 127 {
      return false
    }
  }
  true
}

///|
/// Extracts concatenated fenced ```diff / ```patch blocks from a Markdown body.
pub fn extract_fenced_diffs(body : String) -> String {
  let blocks : Array[String] = []
  let mut in_diff = false
  let mut current : Array[String] = []
  for raw_line in body.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    let trimmed = line.trim().to_owned()
    if !in_diff {
      if trimmed == "```diff" ||
        trimmed == "```patch" ||
        trimmed.has_prefix("```diff ") ||
        trimmed.has_prefix("```patch ") {
        in_diff = true
        current = []
      }
    } else if trimmed == "```" {
      if !current.is_empty() {
        blocks.push(current.join("\n"))
      }
      in_diff = false
      current = []
    } else {
      current.push(line)
    }
  }
  blocks.join("\n\n")
}

///|
priv enum DiffLineKind {
  HunkHeader
  Add
  Del
  Context
  Meta
}

///|
priv struct ParsedDiffLine {
  kind : DiffLineKind
  old_ln : Int32
  new_ln : Int32
  text : String
}

///|
priv struct ParsedDiffFile {
  path : String
  status : String
  mut additions : Int32
  mut deletions : Int32
  mut hunks : Int32
  mut binary : Bool
  redacted_withheld : Bool
  lines : Array[ParsedDiffLine]
}

///|
fn parse_hunk_starts(header : String) -> (Int32, Int32) {
  // Expected: `@@ -12,4 +15,6 @@ ...`
  let mut old_start = 1
  let mut new_start = 1
  for tok in header.split(" ") {
    let s = tok.to_owned()
    if s.has_prefix("-") && s.length() > 1 {
      let num_part = match s[1:].split_once(",") {
        Some((n, _)) => n.to_owned()
        None => s[1:].to_owned()
      }
      old_start = parse_int_or(num_part, 1)
    } else if s.has_prefix("+") && s.length() > 1 {
      let num_part = match s[1:].split_once(",") {
        Some((n, _)) => n.to_owned()
        None => s[1:].to_owned()
      }
      new_start = parse_int_or(num_part, 1)
    }
  }
  (old_start, new_start)
}

///|
fn strip_ab_prefix(raw : String) -> String {
  let s = raw.trim().to_owned()
  if s.has_prefix("a/") || s.has_prefix("b/") {
    s[2:].to_owned()
  } else {
    s
  }
}

///|
/// Parses unified diff text into structured files & hunks.
fn parse_unified_diff(
  diff_text : String,
  redacted_paths : Map[String, Bool],
) -> Array[ParsedDiffFile] {
  let files : Array[ParsedDiffFile] = []
  if diff_text.trim().is_empty() {
    return files
  }
  let mut cur : ParsedDiffFile? = None
  let mut old_ln = 0
  let mut new_ln = 0
  let mut in_hunk = false
  let flush = fn(c : ParsedDiffFile?) { if c is Some(f) { files.push(f) } }
  let ensure_file = fn(path : String, status : String) -> ParsedDiffFile {
    let is_redacted = redacted_paths.contains(path)
    {
      path,
      status,
      additions: 0,
      deletions: 0,
      hunks: 0,
      binary: false,
      redacted_withheld: is_redacted,
      lines: [],
    }
  }
  for raw_line in diff_text.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    if line.has_prefix("diff --git ") {
      flush(cur)
      let rest = line[11:].trim().to_owned()
      let path = match rest.rev_split_once(" ") {
        Some((_, rhs)) => strip_ab_prefix(rhs.to_owned())
        None => strip_ab_prefix(rest)
      }
      cur = Some(ensure_file(path, "modified"))
      in_hunk = false
      continue
    }
    if line.has_prefix("--- ") && !in_hunk {
      let old_p = strip_ab_prefix(line[4:].to_owned())
      match cur {
        None => {
          let label = if old_p == "/dev/null" { "(new file)" } else { old_p }
          cur = Some(
            ensure_file(
              label,
              if old_p == "/dev/null" {
                "added"
              } else {
                "modified"
              },
            ),
          )
        }
        Some(f) =>
          if old_p == "/dev/null" {
            cur = Some({ ..f, status: "added", })
          }
      }
      continue
    }
    if line.has_prefix("+++ ") && !in_hunk {
      let new_p = strip_ab_prefix(line[4:].to_owned())
      match cur {
        None => cur = Some(ensure_file(new_p, "modified"))
        Some(f) =>
          if new_p == "/dev/null" {
            cur = Some({ ..f, status: "deleted", })
          } else if !new_p.is_empty() {
            let is_red = redacted_paths.contains(new_p) || f.redacted_withheld
            cur = Some({ ..f, path: new_p, redacted_withheld: is_red, })
          }
      }
      continue
    }
    if line.has_prefix("rename to ") && !in_hunk {
      let renamed = line[10:].trim().to_owned()
      if cur is Some(f) {
        let is_red = redacted_paths.contains(renamed) || f.redacted_withheld
        cur = Some({
          ..f,
          path: renamed,
          status: "renamed",
          redacted_withheld: is_red,
        })
      }
      continue
    }
    if line.has_prefix("Binary files ") || line == "GIT binary patch" {
      if cur is Some(f) {
        f.binary = true
        if !f.redacted_withheld {
          f.lines.push({ kind: Meta, old_ln: 0, new_ln: 0, text: line, })
        }
      }
      continue
    }
    if line.has_prefix("@@ ") {
      let (os, ns) = parse_hunk_starts(line)
      old_ln = os
      new_ln = ns
      in_hunk = true
      let target = match cur {
        Some(f) => f
        None => {
          let f = ensure_file("patch", "modified")
          cur = Some(f)
          f
        }
      }
      target.hunks = target.hunks + 1
      if !target.redacted_withheld {
        target.lines.push({
          kind: HunkHeader,
          old_ln: 0,
          new_ln: 0,
          text: line,
        })
      }
      continue
    }
    if in_hunk {
      guard cur is Some(f) else { continue }
      if line.has_prefix("+") && !line.has_prefix("+++") {
        f.additions = f.additions + 1
        if !f.redacted_withheld {
          f.lines.push({
            kind: Add,
            old_ln: 0,
            new_ln,
            text: line[1:].to_owned(),
          })
        }
        new_ln = new_ln + 1
      } else if line.has_prefix("-") && !line.has_prefix("---") {
        f.deletions = f.deletions + 1
        if !f.redacted_withheld {
          f.lines.push({
            kind: Del,
            old_ln,
            new_ln: 0,
            text: line[1:].to_owned(),
          })
        }
        old_ln = old_ln + 1
      } else if line.has_prefix("\\ ") {
        if !f.redacted_withheld {
          f.lines.push({ kind: Meta, old_ln: 0, new_ln: 0, text: line, })
        }
      } else if line.has_prefix(" ") {
        if !f.redacted_withheld {
          f.lines.push({
            kind: Context,
            old_ln,
            new_ln,
            text: line[1:].to_owned(),
          })
        }
        old_ln = old_ln + 1
        new_ln = new_ln + 1
      } else if line.is_empty() {
        if !f.redacted_withheld {
          f.lines.push({ kind: Context, old_ln, new_ln, text: "", })
        }
        old_ln = old_ln + 1
        new_ln = new_ln + 1
      }
    }
  }
  flush(cur)
  files
}

///|
/// Bounded O(n) intra-line common-prefix / common-suffix highlight for paired
/// deletion and addition lines. Always returns strictly HTML-escaped markup.
fn inline_diff_highlight(
  old_line : String,
  new_line : String,
) -> (String, String) {
  if old_line.length() > 512 || new_line.length() > 512 || old_line == new_line {
    return (escape_html(old_line), escape_html(new_line))
  }
  let a = old_line.to_array()
  let b = new_line.to_array()
  let alen = a.length()
  let blen = b.length()
  let mut pref = 0
  while pref < alen && pref < blen && a[pref] == b[pref] {
    pref = pref + 1
  }
  let mut suff = 0
  while suff < alen - pref &&
        suff < blen - pref &&
        a[alen - 1 - suff] == b[blen - 1 - suff] {
    suff = suff + 1
  }
  if pref == 0 && suff == 0 {
    return (escape_html(old_line), escape_html(new_line))
  }
  let slice_str = fn(arr : Array[Char], start : Int32, end : Int32) -> String {
    let sb = StringBuilder()
    for idx = start; idx < end; idx = idx + 1 {
      sb.write_char(arr[idx])
    }
    sb.to_string()
  }
  let old_mid = slice_str(a, pref, alen - suff)
  let new_mid = slice_str(b, pref, blen - suff)
  let p_html = escape_html(slice_str(a, 0, pref))
  let s_html = escape_html(slice_str(a, alen - suff, alen))
  let old_html = if old_mid.is_empty() {
    p_html + s_html
  } else {
    p_html +
    "<span class=\"mc-chg\">" +
    escape_html(old_mid) +
    "</span>" +
    s_html
  }
  let new_html = if new_mid.is_empty() {
    p_html + s_html
  } else {
    p_html +
    "<span class=\"mc-chg\">" +
    escape_html(new_mid) +
    "</span>" +
    s_html
  }
  (old_html, new_html)
}

///|
priv struct RiskSignal {
  category : String
  detail : String
}

///|
fn is_test_path(path : String) -> Bool {
  let lower = path.to_lower()
  lower.contains("_test.") ||
  lower.contains("_wbtest.") ||
  lower.contains(".test.") ||
  lower.contains(".spec.") ||
  lower.contains("/tests/") ||
  lower.has_prefix("tests/")
}

///|
fn analyze_risk_signals(
  item : @camp.CampaignItem,
  files : Array[ParsedDiffFile],
  diff_text : String,
  truncated : Bool,
) -> (String, Array[RiskSignal]) {
  let signals : Array[RiskSignal] = []
  let lower_diff = diff_text.to_lower()
  let mut has_code_change = false
  let mut has_test_change = false
  let mut touches_security = false
  let mut touches_exec = false
  let mut touches_schema = false
  let mut touches_contract = false
  let mut touches_ci = false
  for f in files {
    let lp = f.path.to_lower()
    if is_test_path(lp) {
      has_test_change = true
    } else if !lp.has_suffix(".md") {
      has_code_change = true
    }
    if lp.contains("auth") ||
      lp.contains("token") ||
      lp.contains("secret") ||
      lp.contains("security") ||
      lp.contains("csp") ||
      lp.contains("sandbox") ||
      lp.contains("cookie") ||
      lp.contains("login") {
      touches_security = true
    }
    if lp.contains("migration") ||
      lp.contains("schema") ||
      lp.has_suffix(".sql") {
      touches_schema = true
    }
    if lp.contains("contract") ||
      lp.contains("/api/") ||
      lp.has_suffix(".mbti") ||
      lp.contains("openapi") {
      touches_contract = true
    }
    if lp.contains(".github/workflows") ||
      lp.contains("dockerfile") ||
      lp.contains("mise.toml") {
      touches_ci = true
    }
  }
  if lower_diff.contains("innerhtml") ||
    lower_diff.contains("dangerouslysetinnerhtml") ||
    lower_diff.contains("eval(") ||
    lower_diff.contains("sh -c") ||
    lower_diff.contains("symlink") ||
    lower_diff.contains("exec(") {
    touches_exec = true
  }
  if lower_diff.contains("password") ||
    lower_diff.contains("bearer") ||
    lower_diff.contains("jwt") ||
    lower_diff.contains("redacted") ||
    lower_diff.contains("content-security-policy") {
    touches_security = true
  }
  if touches_security {
    signals.push({
      category: "Security / Auth Surface",
      detail: "Diff touches authentication, redaction, token, or CSP/sandbox logic — verify fail-closed behavior and zero secret leakage.",
    })
  }
  if touches_exec {
    signals.push({
      category: "Execution / DOM Sink",
      detail: "Diff references process execution, symlinks, or raw HTML sinks — verify allowlist sanitization and confinement.",
    })
  }
  if touches_schema {
    signals.push({
      category: "Schema / Persistence",
      detail: "Diff touches schema or migration artifacts — verify backward compatibility and rollback path.",
    })
  }
  if touches_contract {
    signals.push({
      category: "Public Contract / API",
      detail: "Diff modifies shared contract types or API surface — verify wire compatibility and generated interfaces.",
    })
  }
  if touches_ci {
    signals.push({
      category: "Build / CI Config",
      detail: "Diff updates build or workflow definitions — verify CI checks remain green across platforms.",
    })
  }
  if has_code_change && !has_test_change {
    signals.push({
      category: "Test Coverage Gap",
      detail: "Code files changed without a matching test file update in this diff — add regression coverage before merge.",
    })
  }
  if truncated {
    signals.push({
      category: "Truncated Diff",
      detail: "Primary diff exceeded the 256 KiB safety cap and was truncated at a line boundary — inspect full git commit locally.",
    })
  }
  let sev = item.severity.trim().to_upper()
  let mut risk = match sev {
    "CRITICAL" => "critical"
    "MAJOR" | "HIGH" => "high"
    "MINOR" | "MEDIUM" => "medium"
    _ => "low"
  }
  if (touches_security || touches_exec) && (risk == "low" || risk == "medium") {
    risk = "high"
  }
  if item.kind.trim().to_lower() == "security" && risk == "low" {
    risk = "medium"
  }
  (risk, signals)
}

///|
/// Builds a safe ID-and-ref-only `/explain-diff-html` skill prompt suitable for
/// copying to clipboard. Never embeds redacted titles or raw diff text.
pub fn build_safe_skill_prompt(
  campaign_id : String,
  item : @camp.CampaignItem,
  source_kind : String,
  source_label : String,
) -> String {
  if item.redacted {
    return ""
  }
  let parts : Array[String] = [
    "/explain-diff-html",
    "campaign=\{campaign_id}",
    "item=\{item.id}",
    "kind=\{item.kind}",
    "severity=\{item.severity}",
  ]
  if !item.repo.is_empty() {
    parts.push("repo=\{item.repo}")
  }
  if !source_label.is_empty() {
    parts.push("source=\{source_kind}:\{source_label}")
  }
  parts.join(" ")
}

///|
fn render_file_diff_html(f : ParsedDiffFile) -> String {
  let sb = StringBuilder()
  let open_attr = if f.lines.length() <= 300 { " open" } else { "" }
  sb.write_string("<details class=\"mc-ex-file\"")
  sb.write_string(open_attr)
  sb.write_string(">\n<summary><span>")
  sb.write_string(escape_html(f.path))
  sb.write_string(" <span class=\"mc-ex-chip\">")
  sb.write_string(escape_html(if f.binary { "binary" } else { f.status }))
  sb.write_string("</span></span><span class=\"mc-ex-file-stats\">")
  sb.write_string("<span class=\"mc-ex-add-txt\">+")
  sb.write_string(f.additions.to_string())
  sb.write_string("</span><span class=\"mc-ex-del-txt\">&minus;")
  sb.write_string(f.deletions.to_string())
  sb.write_string("</span></span></summary>\n")
  if f.redacted_withheld {
    sb.write_string(
      "<div style=\"padding:0.75rem 0.9rem;color:var(--fg-muted)\">Content withheld: this file belongs to a redacted campaign item.</div>\n</details>\n",
    )
    return sb.to_string()
  }
  sb.write_string(
    "<div class=\"mc-ex-diff-scroll\"><table class=\"mc-ex-diff-tbl\"><tbody>\n",
  )
  let lines = f.lines
  let n = lines.length()
  let mut i = 0
  while i < n {
    let cur = lines[i]
    // Pair adjacent single Del + Add for O(n) intra-line highlighting.
    if cur.kind is Del && i + 1 < n && lines[i + 1].kind is Add {
      let nxt = lines[i + 1]
      let (del_html, add_html) = inline_diff_highlight(cur.text, nxt.text)
      sb.write_string("<tr class=\"mc-del\"><td class=\"mc-ex-ln\">")
      sb.write_string(cur.old_ln.to_string())
      sb.write_string(
        "</td><td class=\"mc-ex-ln\"></td><td class=\"mc-ex-mk\">&minus;</td><td class=\"mc-ex-code\">",
      )
      sb.write_string(del_html)
      sb.write_string("</td></tr>\n")
      sb.write_string(
        "<tr class=\"mc-add\"><td class=\"mc-ex-ln\"></td><td class=\"mc-ex-ln\">",
      )
      sb.write_string(nxt.new_ln.to_string())
      sb.write_string(
        "</td><td class=\"mc-ex-mk\">+</td><td class=\"mc-ex-code\">",
      )
      sb.write_string(add_html)
      sb.write_string("</td></tr>\n")
      i = i + 2
      continue
    }
    match cur.kind {
      HunkHeader => {
        sb.write_string(
          "<tr class=\"mc-hunk\"><td class=\"mc-ex-ln\">...</td><td class=\"mc-ex-ln\">...</td><td class=\"mc-ex-mk\">@</td><td class=\"mc-ex-code\">",
        )
        sb.write_string(escape_html(cur.text))
        sb.write_string("</td></tr>\n")
      }
      Add => {
        sb.write_string(
          "<tr class=\"mc-add\"><td class=\"mc-ex-ln\"></td><td class=\"mc-ex-ln\">",
        )
        sb.write_string(cur.new_ln.to_string())
        sb.write_string(
          "</td><td class=\"mc-ex-mk\">+</td><td class=\"mc-ex-code\">",
        )
        sb.write_string(escape_html(cur.text))
        sb.write_string("</td></tr>\n")
      }
      Del => {
        sb.write_string("<tr class=\"mc-del\"><td class=\"mc-ex-ln\">")
        sb.write_string(cur.old_ln.to_string())
        sb.write_string(
          "</td><td class=\"mc-ex-ln\"></td><td class=\"mc-ex-mk\">&minus;</td><td class=\"mc-ex-code\">",
        )
        sb.write_string(escape_html(cur.text))
        sb.write_string("</td></tr>\n")
      }
      Context => {
        sb.write_string("<tr><td class=\"mc-ex-ln\">")
        sb.write_string(cur.old_ln.to_string())
        sb.write_string("</td><td class=\"mc-ex-ln\">")
        sb.write_string(cur.new_ln.to_string())
        sb.write_string(
          "</td><td class=\"mc-ex-mk\"> </td><td class=\"mc-ex-code\">",
        )
        sb.write_string(escape_html(cur.text))
        sb.write_string("</td></tr>\n")
      }
      Meta => {
        sb.write_string(
          "<tr class=\"mc-meta\"><td class=\"mc-ex-ln\"></td><td class=\"mc-ex-ln\"></td><td class=\"mc-ex-mk\">!</td><td class=\"mc-ex-code\">",
        )
        sb.write_string(escape_html(cur.text))
        sb.write_string("</td></tr>\n")
      }
    }
    i = i + 1
  }
  sb.write_string("</tbody></table></div>\n</details>\n")
  sb.to_string()
}

///|
/// Synthesizes a complete, self-contained, XSS-safe visual HTML diff explainer
/// deterministically (zero external API keys, zero JavaScript).
pub fn render_deterministic_explain_html(
  campaign_id : String,
  item : @camp.CampaignItem,
  source_kind : String,
  source_label : String,
  diff_sha : String,
  primary_diff : String,
  staged_triage_diff : String,
  redacted_paths : Map[String, Bool],
  truncated : Bool,
) -> (String, @camp.ExplainDiffStats) {
  let combined_diff = if primary_diff.is_empty() {
    staged_triage_diff
  } else if staged_triage_diff.is_empty() {
    primary_diff
  } else {
    primary_diff + "\n" + staged_triage_diff
  }
  let files = parse_unified_diff(combined_diff, redacted_paths)
  let mut additions = 0
  let mut deletions = 0
  let mut hunks = 0
  for f in files {
    additions = additions + f.additions
    deletions = deletions + f.deletions
    hunks = hunks + f.hunks
  }
  let (risk_level, signals) = analyze_risk_signals(
    item, files, combined_diff, truncated,
  )
  let stats : @camp.ExplainDiffStats = {
    files_changed: files.length(),
    additions,
    deletions,
    hunks,
    risk_level,
    truncated,
  }
  let short_sha = if diff_sha.length() > 10 {
    diff_sha[:10].to_owned()
  } else {
    diff_sha
  }
  let risk_chip_class = match risk_level {
    "critical" => "mc-ex-chip mc-ex-chip-crit"
    "high" => "mc-ex-chip mc-ex-chip-warn"
    _ => "mc-ex-chip mc-ex-chip-accent"
  }
  let body = StringBuilder()
  body.write_string("<main class=\"mc-ex-wrap\">\n")
  // 1. Header
  body.write_string("<header class=\"mc-ex-head\">\n<div class=\"mc-ex-meta\">")
  body.write_string("<span class=\"mc-ex-chip mc-ex-chip-accent\">")
  body.write_string(escape_html(item.id))
  body.write_string("</span><span class=\"")
  body.write_string(risk_chip_class)
  body.write_string("\">")
  body.write_string(escape_html(item.severity))
  body.write_string("</span><span class=\"mc-ex-chip\">")
  body.write_string(escape_html(item.kind))
  body.write_string("</span><span class=\"mc-ex-chip\">")
  body.write_string(escape_html(item.tier))
  body.write_string("</span>")
  if !item.repo.is_empty() {
    body.write_string("<span class=\"mc-ex-chip\">repo: ")
    body.write_string(escape_html(item.repo))
    body.write_string("</span>")
  }
  body.write_string("<span class=\"mc-ex-chip\">")
  body.write_string(escape_html(source_kind))
  if !source_label.is_empty() {
    body.write_string(" &middot; ")
    body.write_string(escape_html(source_label))
  }
  body.write_string("</span><span class=\"mc-ex-chip\">sha ")
  body.write_string(escape_html(short_sha))
  body.write_string("</span></div>\n<h1 class=\"mc-ex-title\">")
  body.write_string(escape_html(item.title))
  body.write_string("</h1>\n<p class=\"mc-ex-sub\">Campaign <code>")
  body.write_string(escape_html(campaign_id))
  body.write_string("</code> &middot; Stage: ")
  body.write_string(escape_html(@camp.stage_label(item.stage)))
  if !item.fix_pr.is_empty() {
    body.write_string(" &middot; Fix PR: <code>")
    body.write_string(escape_html(item.fix_pr))
    body.write_string("</code>")
  }
  body.write_string("</p>\n</header>\n")
  // 2. KPI Strip
  body.write_string(
    "<section class=\"mc-ex-kpis\" aria-label=\"Diff summary metrics\">\n",
  )
  body.write_string("<div class=\"mc-ex-kpi\"><div class=\"mc-ex-kpi-val\">")
  body.write_string(stats.files_changed.to_string())
  body.write_string(
    "</div><div class=\"mc-ex-kpi-lbl\">Files changed</div></div>\n",
  )
  body.write_string(
    "<div class=\"mc-ex-kpi\"><div class=\"mc-ex-kpi-val\"><span class=\"mc-ex-add-txt\">+",
  )
  body.write_string(stats.additions.to_string())
  body.write_string("</span> / <span class=\"mc-ex-del-txt\">&minus;")
  body.write_string(stats.deletions.to_string())
  body.write_string(
    "</span></div><div class=\"mc-ex-kpi-lbl\">Line delta</div></div>\n",
  )
  body.write_string("<div class=\"mc-ex-kpi\"><div class=\"mc-ex-kpi-val\">")
  body.write_string(escape_html(risk_level.to_upper()))
  body.write_string(
    "</div><div class=\"mc-ex-kpi-lbl\">Risk level</div></div>\n",
  )
  body.write_string("<div class=\"mc-ex-kpi\"><div class=\"mc-ex-kpi-val\">")
  body.write_string(item.findings.length().to_string())
  body.write_string(
    "</div><div class=\"mc-ex-kpi-lbl\">Rule findings</div></div>\n",
  )
  body.write_string("</section>\n")
  // 3. Executive Summary
  body.write_string("<section class=\"mc-ex-sec\"><h2>Executive Summary</h2>\n")
  if files.is_empty() {
    body.write_string(
      "<p>No local git commit or fenced unified diff was attached to this item yet; this brief synthesizes the item's structured evidence (symptom, impact, proposed fix, and inline findings) for human triage.</p>\n",
    )
  } else {
    body.write_string("<p>This patch modifies <strong>")
    body.write_string(stats.files_changed.to_string())
    body.write_string("</strong> file(s) across <strong>")
    body.write_string(stats.hunks.to_string())
    body.write_string("</strong> hunk(s) (<span class=\"mc-ex-add-txt\">+")
    body.write_string(stats.additions.to_string())
    body.write_string("</span> / <span class=\"mc-ex-del-txt\">&minus;")
    body.write_string(stats.deletions.to_string())
    body.write_string("</span>) for <strong>")
    body.write_string(escape_html(item.severity))
    body.write_string("</strong> ")
    body.write_string(escape_html(item.kind))
    body.write_string(" item <code>")
    body.write_string(escape_html(item.id))
    body.write_string("</code> (evidence tier: ")
    body.write_string(escape_html(item.tier))
    body.write_string(").</p>\n")
  }
  if !item.symptom.is_empty() {
    body.write_string("<h3>Symptom</h3><p>")
    body.write_string(escape_html(item.symptom))
    body.write_string("</p>\n")
  }
  if !item.impact.is_empty() {
    body.write_string("<h3>Impact</h3><p>")
    body.write_string(escape_html(item.impact))
    body.write_string("</p>\n")
  }
  if !item.proposed_fix.is_empty() {
    body.write_string("<h3>Proposed Fix</h3><p>")
    body.write_string(escape_html(item.proposed_fix))
    body.write_string("</p>\n")
  }
  body.write_string("</section>\n")
  // 4. Risk & Blast Radius
  if !signals.is_empty() || !item.findings.is_empty() {
    let callout_cls = if risk_level == "critical" {
      "mc-ex-callout crit"
    } else {
      "mc-ex-callout"
    }
    body.write_string("<section class=\"")
    body.write_string(callout_cls)
    body.write_string(
      "\"><h2 style=\"margin:0 0 0.25rem;font-size:0.95rem\">Risk &amp; Blast Radius</h2>",
    )
    body.write_string(
      "<p class=\"mc-ex-callout-note\">Heuristic signals &mdash; confirm against surrounding context before approving.</p><ul class=\"mc-ex-list\">\n",
    )
    for sig in signals {
      body.write_string("<li><strong>")
      body.write_string(escape_html(sig.category))
      body.write_string(":</strong> ")
      body.write_string(escape_html(sig.detail))
      body.write_string("</li>\n")
    }
    for finding in item.findings {
      body.write_string("<li><code>")
      body.write_string(escape_html(finding.rule_id))
      body.write_string("</code> (")
      body.write_string(escape_html(finding.severity))
      body.write_string("): ")
      body.write_string(escape_html(finding.message))
      body.write_string("</li>\n")
    }
    body.write_string("</ul></section>\n")
  }
  // 5. File-by-File Annotated Diff
  body.write_string(
    "<section class=\"mc-ex-sec\"><h2>File-by-File Annotated Diff</h2>\n",
  )
  if files.is_empty() {
    body.write_string(
      "<p>Attach <code>hunt.commit</code>, <code>hunt.base_ref</code> + <code>hunt.head_ref</code>, or a fenced <code>diff</code> block in <code>",
    )
    body.write_string(escape_html(item.rel_path))
    body.write_string("</code> to render line-by-line hunks here.</p>\n")
  } else {
    for f in files {
      body.write_string(render_file_diff_html(f))
    }
  }
  body.write_string("</section>\n")
  // 6. Verification & Rollback Checklist
  body.write_string(
    "<section class=\"mc-ex-sec\"><h2>Verification &amp; Rollback Checklist</h2>\n<ul class=\"mc-ex-checklist\">\n",
  )
  body.write_string(
    "<li>&#9744; Confirm the diff addresses the documented symptom without introducing regressions in adjacent paths.</li>\n",
  )
  body.write_string(
    "<li>&#9744; Run unit and integration test suites covering the affected module(s).</li>\n",
  )
  if source_kind == "git_commit" && !source_label.is_empty() {
    body.write_string("<li>&#9744; Rollback path verified: <code>git revert ")
    body.write_string(escape_html(source_label))
    body.write_string("</code> cleanly reverses this change.</li>\n")
  } else {
    body.write_string(
      "<li>&#9744; Confirm a clean rollback or feature-flag toggle exists if post-deploy telemetry degrades.</li>\n",
    )
  }
  body.write_string(
    "<li>&#9744; Record human triage decision (Approve, Accept Risk with expiry, Defer, or Reject) in the campaign register.</li>\n",
  )
  body.write_string("</ul></section>\n</main>\n")
  let html = wrap_canonical_html_shell(
    "Diff Explainer — \{item.id}",
    body.to_string(),
  )
  (html, stats)
}
