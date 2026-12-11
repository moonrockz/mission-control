// Deterministic tests of the embedded skill files (design SKL-3): command names,
// repository links and heading anchors, no MoonBit commands, and full-bundle coverage.

///|
let repo_blob_prefix : String = "https://github.com/moonrockz/mission-control/blob/"

///|
let moon_subcommands : ReadOnlyArray[String] = [
  "build", "test", "check", "fmt", "run", "update", "add", "info", "install",
]

///|
priv struct FenceState {
  marker : Char
  length : Int32
}

///|
/// Parse an opening or closing fenced code block marker (` ``` ` or `~~~`) on `line`.
fn fence_marker(line : String) -> (Char, Int32, String)? {
  let mut i = 0
  let mut spaces = 0
  while i < line.length() && spaces < 3 && line.code_unit_at(i) == 0x20 {
    i += 1
    spaces += 1
  }
  guard i < line.length() else { return None }
  let first = line.code_unit_at(i)
  let marker = if first == 0x60 {
    '`'
  } else if first == 0x7E {
    '~'
  } else {
    return None
  }
  let mut count = 0
  while i + count < line.length() && line.code_unit_at(i + count) == first {
    count += 1
  }
  guard count >= 3 else { return None }
  let rest = line[i + count:].to_owned()
  Some((marker, count, rest))
}

///|
/// Advance the fenced-code state for `line`. Returns `(next_state, is_fence_delimiter)`.
fn step_fence(state : FenceState?, line : String) -> (FenceState?, Bool) {
  match state {
    None =>
      match fence_marker(line) {
        Some((marker, length, rest)) =>
          // CommonMark: backtick info strings cannot contain backticks.
          if marker == '`' && rest.contains("`") {
            (None, false)
          } else {
            (Some({ marker, length, }), true)
          }
        None => (None, false)
      }
    Some(open) =>
      match fence_marker(line) {
        Some((marker, length, rest)) if marker == open.marker &&
          length >= open.length &&
          rest.trim(chars=" \t\r").is_empty() => (None, true)
        _ => (Some(open), false)
      }
  }
}

///|
/// Split a non-fenced Markdown line into inline code spans and prose segments.
fn split_inline_code(line : String) -> (Array[String], Array[String]) {
  let code_spans : Array[String] = []
  let prose : Array[String] = []
  let mut i = 0
  let mut prose_start = 0
  let len = line.length()
  while i < len {
    if line.code_unit_at(i) == 0x60 {
      let mut tick_count = 0
      while i + tick_count < len && line.code_unit_at(i + tick_count) == 0x60 {
        tick_count += 1
      }
      // Search for a matching closing run of exactly `tick_count` backticks.
      let mut j = i + tick_count
      let mut close_at : Int32? = None
      while j < len {
        if line.code_unit_at(j) == 0x60 {
          let mut run = 0
          while j + run < len && line.code_unit_at(j + run) == 0x60 {
            run += 1
          }
          if run == tick_count {
            close_at = Some(j)
            break
          }
          j += run
        } else {
          j += 1
        }
      }
      match close_at {
        Some(end) => {
          if i > prose_start {
            prose.push(line[prose_start:i].to_owned())
          }
          code_spans.push(line[i + tick_count:end].to_owned())
          i = end + tick_count
          prose_start = i
        }
        None => i += tick_count
      }
    } else {
      i += 1
    }
  }
  if prose_start < len {
    prose.push(line[prose_start:len].to_owned())
  }
  (code_spans, prose)
}

///|
fn is_word_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '-' ||
  c == '_'
}

///|
/// Extract words (`[A-Za-z0-9_-]+`) with their UTF-16 start/end offsets in `text`.
fn word_spans(text : String) -> Array[(Int32, Int32, String)] {
  let out : Array[(Int32, Int32, String)] = []
  let mut i = 0
  let len = text.length()
  while i < len {
    let cu = text.code_unit_at(i).to_int()
    if cu < 128 && is_word_char(cu.unsafe_to_char()) {
      let start = i
      while i < len {
        let next_cu = text.code_unit_at(i).to_int()
        if next_cu < 128 && is_word_char(next_cu.unsafe_to_char()) {
          i += 1
        } else {
          break
        }
      }
      out.push((start, i, text[start:i].to_owned()))
    } else {
      i += 1
    }
  }
  out
}

///|
fn words_in(text : String) -> Array[String] {
  word_spans(text).map(span => span.2)
}

///|
fn whitespace_tokens(text : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for c in text {
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' {
      let token = buf.to_string()
      if !token.is_empty() {
        out.push(token)
        buf.reset()
      }
    } else {
      buf.write_char(c)
    }
  }
  let tail = buf.to_string()
  if !tail.is_empty() {
    out.push(tail)
  }
  out
}

///|
/// Longest matching row in `tools_table` at the start of `words` (same rule as `@commands.longest_path`).
fn longest_tools_row(
  words : ArrayView[String],
  tools_table : Array[@commands.CommandRow],
) -> @commands.CommandRow? {
  let mut found : @commands.CommandRow? = None
  for candidate in tools_table {
    let path = candidate.path()
    guard path.length() <= words.length() else { continue }
    let mut matches = true
    for i, word in path {
      let given = words[i]
      let same = given == word ||
        (word == "help" && @commands.help_aliases.contains(given))
      if !same {
        matches = false
        break
      }
    }
    if matches &&
      (found is None || found.unwrap().path().length() < path.length()) {
      found = Some(candidate)
    }
  }
  found
}

///|
/// Validate one command candidate (inline code span or fenced block line) at `line_no`.
fn check_command_candidate(
  candidate : String,
  line_no : Int32,
  tools_table : Array[@commands.CommandRow],
  failures : Array[String],
) -> Unit {
  let tokens = whitespace_tokens(candidate)
  guard tokens.length() > 0 else { return }
  match tokens[0] {
    "mission-control-tools" => {
      if tokens.length() == 1 {
        return
      }
      let args = tokens[1:]
      match longest_tools_row(args, tools_table) {
        None => {
          let cmd = args.iter().join(" ")
          failures.push(
            "line \{line_no}: unknown command 'mission-control-tools \{cmd}'",
          )
        }
        Some(row) => {
          let rest = args[row.path().length():]
          let mut expect_value = false
          for word in rest {
            if expect_value {
              expect_value = false
              continue
            }
            if word.has_prefix("-") {
              let opt_name = match word.find("=") {
                Some(eq) => word[:eq].to_owned()
                None => word
              }
              match row.option(opt_name) {
                Some(opt) =>
                  expect_value = !word.contains("=") && opt.takes_value()
                None =>
                  if @commands.help_aliases.contains(opt_name) {
                    expect_value = false
                  } else {
                    failures.push(
                      "line \{line_no}: unknown option '\{opt_name}' for 'mission-control-tools \{row.name()}'",
                    )
                    expect_value = false
                  }
              }
              continue
            }
            if word.has_prefix("<") || word.has_prefix("[") {
              continue
            }
            failures.push(
              "line \{line_no}: use a placeholder in place of '\{word}' in '\{candidate.trim()}'",
            )
          }
        }
      }
    }
    "mission-control" => {
      if tokens.length() == 1 {
        return
      }
      let args = tokens[1:]
      let rest : ArrayView[String] = try {
        let (_, trailing) = @contracts.Command::parse(args)
        trailing
      } catch {
        @contracts.MissingVerb(noun) =>
          if @contracts.nouns.contains(noun) {
            args[noun.path().length():]
          } else {
            let cmd = args.iter().join(" ")
            failures.push(
              "line \{line_no}: unknown command 'mission-control \{cmd}'",
            )
            return
          }
        @contracts.UnknownCommand(unknown) => {
          failures.push(
            "line \{line_no}: unknown command 'mission-control \{unknown}'",
          )
          return
        }
      }
      let mut expect_value = false
      for word in rest {
        if word.has_prefix("-") {
          expect_value = !word.contains("=")
          continue
        }
        if expect_value {
          expect_value = false
          continue
        }
        if word.has_prefix("<") || word.has_prefix("[") {
          continue
        }
        failures.push(
          "line \{line_no}: use a placeholder in place of '\{word}' in '\{candidate.trim()}'",
        )
      }
    }
    _ => ()
  }
}

///|
/// Design SKL-3 command-name check on `text`.
fn check_commands(
  text : String,
  tools_table~ : Array[@commands.CommandRow] = @commands.table(),
) -> Array[String] {
  let failures : Array[String] = []
  let mut fence : FenceState? = None
  let lines = text
    .split("\n")
    .map(l => l.trim_end(chars="\r").to_owned())
    .collect()
  for idx, line in lines {
    let line_no = idx + 1
    let (next_fence, is_delim) = step_fence(fence, line)
    if is_delim {
      fence = next_fence
      continue
    }
    match fence {
      Some(_) => check_command_candidate(line, line_no, tools_table, failures)
      None => {
        let (code_spans, prose_segments) = split_inline_code(line)
        for span in code_spans {
          check_command_candidate(span, line_no, tools_table, failures)
        }
        for segment in prose_segments {
          if words_in(segment).contains("mission-control-tools") {
            failures.push(
              "line \{line_no}: 'mission-control-tools' must be inside a code span",
            )
          }
        }
      }
    }
  }
  failures
}

///|
/// Strip inline Markdown link targets (`[label](url)` -> `label`) and code
/// backticks from heading text before slugging, matching GitHub's rendered text.
fn rendered_heading_text(heading : String) -> String {
  let chars = heading.trim(chars=" \t").iter().collect()
  let out = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '`' {
      i += 1
      continue
    }
    if c == '[' {
      // Find matching `](...)`
      let mut close_bracket = -1
      let mut j = i + 1
      while j < chars.length() {
        if chars[j] == ']' {
          close_bracket = j
          break
        }
        j += 1
      }
      if close_bracket > i &&
        close_bracket + 1 < chars.length() &&
        chars[close_bracket + 1] == '(' {
        let mut close_paren = -1
        let mut k = close_bracket + 2
        while k < chars.length() {
          if chars[k] == ')' {
            close_paren = k
            break
          }
          k += 1
        }
        if close_paren > close_bracket + 1 {
          for idx in (i + 1)..<close_bracket {
            if chars[idx] != '`' {
              out.write_char(chars[idx])
            }
          }
          i = close_paren + 1
          continue
        }
      }
    }
    out.write_char(c)
    i += 1
  }
  out.to_string()
}

///|
/// GitHub heading slug rule (github-slugger / design SKL-3): take rendered
/// heading text, lowercase, keep letters (including non-ASCII letters),
/// digits, `_`, `-`, and spaces, then replace each space with `-`.
fn github_heading_slug(heading : String) -> String {
  let buf = StringBuilder()
  for c in rendered_heading_text(heading) {
    let code = c.to_int()
    let lower = if c >= 'A' && c <= 'Z' {
      (code + 32).unsafe_to_char()
    } else if (code >= 0xC0 && code <= 0xD6) || (code >= 0xD8 && code <= 0xDE) {
      (code + 32).unsafe_to_char()
    } else {
      c
    }
    let lcode = lower.to_int()
    if (lower >= 'a' && lower <= 'z') ||
      (lower >= '0' && lower <= '9') ||
      lower == '-' ||
      lower == '_' ||
      (lcode >= 0xC0 && lcode != 0xD7 && lcode != 0xF7) {
      buf.write_char(lower)
    } else if lower == ' ' {
      buf.write_char('-')
    }
  }
  buf.to_string()
}

///|
/// Extract all GitHub heading slugs from Markdown `content` (ignoring fenced code blocks).
fn heading_slugs(content : String) -> Array[String] {
  let slugs : Array[String] = []
  let seen : Map[String, Int32] = Map([])
  let mut fence : FenceState? = None
  for raw in content.split("\n") {
    let line = raw.trim_end(chars="\r").to_owned()
    let (next_fence, is_delim) = step_fence(fence, line)
    if is_delim {
      fence = next_fence
      continue
    }
    guard fence is None else { continue }
    let trimmed = line.trim_start(chars=" ").to_owned()
    let leading_spaces = line.length() - trimmed.length()
    guard leading_spaces <= 3 else { continue }
    let mut hashes = 0
    while hashes < trimmed.length() && trimmed.code_unit_at(hashes) == 0x23 {
      hashes += 1
    }
    guard hashes >= 1 && hashes <= 6 else { continue }
    let rest = trimmed[hashes:].to_owned()
    guard rest.is_empty() || rest.has_prefix(" ") || rest.has_prefix("\t") else {
      continue
    }
    let heading_text = rest
      .trim(chars=" \t")
      .trim_end(chars="#")
      .trim(chars=" \t")
      .to_owned()
    let base = github_heading_slug(heading_text)
    let count = seen.get(base).unwrap_or(0)
    seen[base] = count + 1
    let slug = if count == 0 { base } else { "\{base}-\{count}" }
    slugs.push(slug)
  }
  slugs
}

///|
let repo_url_prefix : String = "https://github.com/moonrockz/mission-control/"

///|
/// Extract all Mission Control repository URLs from `prose`, covering inline
/// links `[t](url)`, reference definitions `[id]: url`, `<url>` autolinks, and
/// bare URLs.
fn extract_repo_links(prose : String) -> Array[String] {
  let urls : Array[String] = []
  let mut from = 0
  while from < prose.length() {
    guard prose[from:].find(repo_url_prefix) is Some(at) else { break }
    let url_start = from + at
    let rest = prose[url_start:]
    let mut end_rel = 0
    while end_rel < rest.length() {
      let cu = rest.code_unit_at(end_rel)
      // Stop at whitespace, closing delimiters, quotes, or angle brackets.
      if cu == 0x29 ||
        cu == 0x3E ||
        cu == 0x20 ||
        cu == 0x09 ||
        cu == 0x22 ||
        cu == 0x27 {
        break
      }
      end_rel += 1
    }
    let mut url = prose[url_start:url_start + end_rel].to_owned()
    while url.has_suffix(".") || url.has_suffix(",") || url.has_suffix(";") {
      url = url[:url.length() - 1].to_owned()
    }
    urls.push(url)
    from = url_start + end_rel
  }
  urls
}

///|
/// Collect all unique repository-relative paths referenced by `repo_blob_prefix` links in `text`.
fn linked_repo_paths(text : String) -> Array[String] {
  let paths : Array[String] = []
  let mut fence : FenceState? = None
  for raw in text.split("\n") {
    let line = raw.trim_end(chars="\r").to_owned()
    let (next_fence, is_delim) = step_fence(fence, line)
    if is_delim {
      fence = next_fence
      continue
    }
    guard fence is None else { continue }
    let (_, prose_segments) = split_inline_code(line)
    for segment in prose_segments {
      for url in extract_repo_links(segment) {
        guard url.has_prefix(repo_blob_prefix) else { continue }
        let after = url[repo_blob_prefix.length():].to_owned()
        if after.find("/") is Some(slash) {
          let path_and_anchor = after[slash + 1:].to_owned()
          let file_path = match path_and_anchor.find("#") {
            Some(hash) => path_and_anchor[:hash].to_owned()
            None => path_and_anchor
          }
          if !file_path.is_empty() && !paths.contains(file_path) {
            paths.push(file_path)
          }
        }
      }
    }
  }
  paths
}

///|
/// Design SKL-3 link check on `text`.
fn check_links(
  text : String,
  expected_version : String,
  read_file : (String) -> String?,
) -> Array[String] {
  let failures : Array[String] = []
  let expected_tag = "tools-v\{expected_version}"
  let mut fence : FenceState? = None
  let lines = text
    .split("\n")
    .map(l => l.trim_end(chars="\r").to_owned())
    .collect()
  for idx, line in lines {
    let line_no = idx + 1
    let (next_fence, is_delim) = step_fence(fence, line)
    if is_delim {
      fence = next_fence
      continue
    }
    guard fence is None else { continue }
    let (_, prose_segments) = split_inline_code(line)
    for segment in prose_segments {
      for url in extract_repo_links(segment) {
        guard url.has_prefix(repo_blob_prefix) else {
          failures.push(
            "line \{line_no}: repository link '\{url}' must use '\{repo_blob_prefix}\{expected_tag}/...'",
          )
          continue
        }
        let after = url[repo_blob_prefix.length():].to_owned()
        guard after.find("/") is Some(slash) else {
          failures.push("line \{line_no}: malformed link '\{url}'")
          continue
        }
        let tag = after[:slash].to_owned()
        let path_and_anchor = after[slash + 1:].to_owned()
        if tag != expected_tag {
          failures.push(
            "line \{line_no}: link '\{url}' has tag '\{tag}', expected '\{expected_tag}'",
          )
        }
        let (file_path, anchor) = match path_and_anchor.find("#") {
          Some(hash) =>
            (
              path_and_anchor[:hash].to_owned(),
              Some(path_and_anchor[hash + 1:].to_owned()),
            )
          None => (path_and_anchor, None)
        }
        if file_path.is_empty() {
          failures.push("line \{line_no}: link '\{url}' has no file path")
          continue
        }
        match read_file(file_path) {
          None =>
            failures.push(
              "line \{line_no}: link '\{url}' points to missing file '\{file_path}'",
            )
          Some(content) =>
            if anchor is Some(slug) {
              let slugs = heading_slugs(content)
              if !slugs.contains(slug) {
                failures.push(
                  "line \{line_no}: link '\{url}' has broken anchor '#\{slug}' in '\{file_path}'",
                )
              }
            }
        }
      }
    }
  }
  failures
}

///|
/// Design SKL-3 no-MoonBit check on `text`.
fn check_no_moonbit(text : String) -> Array[String] {
  let failures : Array[String] = []
  let mut fence : FenceState? = None
  let lines = text
    .split("\n")
    .map(l => l.trim_end(chars="\r").to_owned())
    .collect()
  for idx, line in lines {
    let line_no = idx + 1
    let (next_fence, is_delim) = step_fence(fence, line)
    if is_delim {
      fence = next_fence
      continue
    }
    if line.to_lower().contains(".mbtx") {
      failures.push("line \{line_no}: '.mbtx' is forbidden in a consumer skill")
    }
    let spans = word_spans(line)
    for i, span in spans {
      let (_, end, word) = span
      let lower_word = word.to_lower()
      if lower_word == "moonx" {
        failures.push(
          "line \{line_no}: word 'moonx' is forbidden in a consumer skill",
        )
      }
      if lower_word == "moon" && i + 1 < spans.length() {
        let (next_start, _, next_word) = spans[i + 1]
        let lower_next = next_word.to_lower()
        let between = line[end:next_start].to_owned()
        if between.trim(chars=" \t").is_empty() &&
          moon_subcommands.contains(lower_next) {
          failures.push(
            "line \{line_no}: command 'moon \{lower_next}' is forbidden in a consumer skill",
          )
        }
      }
    }
    match fence {
      Some(_) => {
        let tokens = whitespace_tokens(line)
        if tokens.length() > 0 && tokens[0].to_lower() == "moon" {
          failures.push(
            "line \{line_no}: fenced command 'moon' is forbidden in a consumer skill",
          )
        }
      }
      None => {
        let (code_spans, _) = split_inline_code(line)
        for span in code_spans {
          let tokens = whitespace_tokens(span)
          if tokens.length() > 0 && tokens[0].to_lower() == "moon" {
            failures.push(
              "line \{line_no}: code span command 'moon' is forbidden in a consumer skill",
            )
          }
        }
      }
    }
  }
  failures
}

///|
/// Return each skill file in `sources` that was not read by all three checks.
fn unchecked_skill_files(
  sources : Array[(String, String)],
  checked_commands : Array[String],
  checked_links : Array[String],
  checked_no_moonbit : Array[String],
) -> Array[String] {
  let missing : Array[String] = []
  for source in sources {
    let path = source.0
    if !checked_commands.contains(path) ||
      !checked_links.contains(path) ||
      !checked_no_moonbit.contains(path) {
      missing.push(path)
    }
  }
  missing
}

///|
/// Read the `version = "X.Y.Z"` line of a `moon.mod` text.
fn tools_mod_version(moon_mod : String) -> String? {
  for line in moon_mod.split("\n") {
    let line = line.trim_end(chars="\r").to_owned()
    if line.has_prefix("version = \"") {
      let rest = line[11:]
      if rest.find("\"") is Some(end) {
        return Some(rest[:end].to_owned())
      }
    }
  }
  None
}

///|
/// Locate the repository root from the working directory of `moon test`.
async fn locate_repo_root() -> String {
  if @async_fs.exists("apps/tools/moon.mod") {
    "."
  } else if @async_fs.exists("../../apps/tools/moon.mod") {
    "../.."
  } else {
    fail("cannot locate repository root with apps/tools/moon.mod")
  }
}

///|
/// Read `apps/tools/moon.mod` version and preload each repository file in `paths`.
async fn load_repo_files(
  paths : Array[String],
) -> (String, Map[String, String]) {
  let root = locate_repo_root()
  let moon_mod = @async_fs.read_file("\{root}/apps/tools/moon.mod").text()
  guard tools_mod_version(moon_mod) is Some(version) else {
    fail("apps/tools/moon.mod has no version line")
  }
  let cache : Map[String, String] = Map([])
  for path in paths {
    let full = "\{root}/\{path}"
    let is_regular = (@async_fs.kind(full, follow_symlink=true) is Regular) catch {
      _ => false
    }
    if is_regular {
      cache[path] = @async_fs.read_file(full).text()
    }
  }
  (version, cache)
}

///|
test "command-name check accepts valid commands, help aliases, placeholders and release line" {
  let text =
    #|This skill is from `mission-control-tools` 0.3.0.
    #|
    #|Run `mission-control --help` or `mission-control kb` for the main CLI.
    #|Run `mission-control-tools help`, `mission-control-tools factory help`, and `mission-control-tools openspec help`.
    #|Run `mission-control-tools factory open <change-id>` and `mission-control-tools factory install --agents claude,codex`.
    #|Run `mission-control-tools factory converge --base <ref> --json`.
    #|
    #|```shell
    #|mission-control-tools openspec check --bundle
    #|mission-control-tools factory check --bundle --json
    #|mission-control kb validate
    #|```
    #|
  assert_eq(check_commands(text), [])
}

///|
test "command-name check rejects unknown commands, unremoved rows, concrete args and bare prose names" {
  let renamed = "Run `mission-control-tools openspec verify`.\n"
  let renamed_failures = check_commands(renamed)
  assert_eq(renamed_failures.length(), 1)
  assert_true(
    renamed_failures[0].contains("line 1") &&
    renamed_failures[0].contains("unknown command") &&
    renamed_failures[0].contains("openspec verify"),
    msg=renamed_failures[0],
  )

  // Missing-row negative case against the real command table (`factory deploy` is unregistered).
  let unregistered = "Run `mission-control-tools factory deploy`.\n"
  let unregistered_failures = check_commands(unregistered)
  assert_eq(unregistered_failures.length(), 1)
  assert_true(
    unregistered_failures[0].contains("line 1") &&
    unregistered_failures[0].contains("unknown command") &&
    unregistered_failures[0].contains("factory deploy"),
    msg=unregistered_failures[0],
  )

  // Missing-row negative case with `factory converge` omitted from the table (spec scenario).
  let without_converge = @commands.table().filter(row => {
    row.path() != ["factory", "converge"]
  })
  let converge_missing = check_commands(
    "Line 1\nRun `mission-control-tools factory converge`.\n",
    tools_table=without_converge,
  )
  assert_eq(converge_missing.length(), 1)
  assert_true(
    converge_missing[0].contains("line 2") &&
    converge_missing[0].contains("unknown command") &&
    converge_missing[0].contains("factory converge"),
    msg=converge_missing[0],
  )

  // Concrete positional arguments without placeholders fail and name the word and line.
  let concrete_open = check_commands(
    "Intro\nRun `mission-control-tools factory open add-widget`.\n",
  )
  assert_eq(concrete_open.length(), 1)
  assert_true(
    concrete_open[0].contains("line 2") &&
    concrete_open[0].contains("use a placeholder") &&
    concrete_open[0].contains("add-widget"),
    msg=concrete_open[0],
  )

  let concrete_check = check_commands(
    "Run `mission-control-tools openspec check consumer`.\n",
  )
  assert_eq(concrete_check.length(), 1)
  assert_true(
    concrete_check[0].contains("line 1") &&
    concrete_check[0].contains("use a placeholder") &&
    concrete_check[0].contains("consumer"),
    msg=concrete_check[0],
  )

  // Prose line with `mission-control-tools` outside a code span fails.
  let bare_prose = check_commands("Run mission-control-tools version.\n")
  assert_eq(bare_prose.length(), 1)
  assert_true(
    bare_prose[0].contains("line 1") &&
    bare_prose[0].contains("mission-control-tools") &&
    bare_prose[0].contains("code span"),
    msg=bare_prose[0],
  )
}

///|
test "link check accepts valid release links and rejects wrong tags, missing files and broken anchors" {
  let files : Map[String, String] = Map([
    (
      "SOFTWARE_FACTORY.md", "# Software factory\n\n## Stages of a change\n\n## Delivery flows\n",
    ),
    ("docs/guides/factory-ledger.md", "# Factory situation ledger\n"),
  ])
  let reader = (path : String) => files.get(path)

  let valid =
    #|See [Stages](https://github.com/moonrockz/mission-control/blob/tools-v0.3.0/SOFTWARE_FACTORY.md#stages-of-a-change),
    #|[Flows](https://github.com/moonrockz/mission-control/blob/tools-v0.3.0/SOFTWARE_FACTORY.md#delivery-flows),
    #|and [Ledger](https://github.com/moonrockz/mission-control/blob/tools-v0.3.0/docs/guides/factory-ledger.md).
    #|
  assert_eq(check_links(valid, "0.3.0", reader), [])

  let wrong_tag = check_links(
    "[Ledger](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/docs/guides/factory-ledger.md)\n",
    "0.3.0", reader,
  )
  assert_eq(wrong_tag.length(), 1)
  assert_true(
    wrong_tag[0].contains("tools-v0.2.0") &&
    wrong_tag[0].contains("tools-v0.3.0"),
    msg=wrong_tag[0],
  )

  let missing_file = check_links(
    "[Missing](https://github.com/moonrockz/mission-control/blob/tools-v0.3.0/docs/guides/nope.md)\n",
    "0.3.0", reader,
  )
  assert_eq(missing_file.length(), 1)
  assert_true(
    missing_file[0].contains("missing file") &&
    missing_file[0].contains("docs/guides/nope.md"),
    msg=missing_file[0],
  )

  let broken_anchor = check_links(
    "[Broken](https://github.com/moonrockz/mission-control/blob/tools-v0.3.0/SOFTWARE_FACTORY.md#no-such-heading)\n",
    "0.3.0", reader,
  )
  assert_eq(broken_anchor.length(), 1)
  assert_true(
    broken_anchor[0].contains("broken anchor") &&
    broken_anchor[0].contains("#no-such-heading"),
    msg=broken_anchor[0],
  )
}

///|
async test "SOFTWARE_FACTORY.md anchors stages-of-a-change and delivery-flows resolve in this commit" {
  let (version, cache) = load_repo_files(["SOFTWARE_FACTORY.md"])
  let text =
    $|[Stages of a change](https://github.com/moonrockz/mission-control/blob/tools-v\{version}/SOFTWARE_FACTORY.md#stages-of-a-change)
    $|[Delivery flows](https://github.com/moonrockz/mission-control/blob/tools-v\{version}/SOFTWARE_FACTORY.md#delivery-flows)
    $|
  assert_eq(check_links(text, version, path => cache.get(path)), [])
}

///|
test "no-MoonBit check rejects moon commands, moonx and .mbtx while allowing MoonBit and moonrockz" {
  let allowed =
    #|Its rules about MoonBit commands apply only to Mission Control; follow your own `AGENTS.md`.
    #|Install `moonrockz-design` from `moonrockz/mission-control`.
    #|
  assert_eq(check_no_moonbit(allowed), [])

  for
    bad in [
      ("Run `moon test`.\n", "moon test"),
      ("Run `moon add pkg`.\n", "moon add"),
      ("Run `moonx scripts/x.mbtx`.\n", "moonx"),
      ("Run moonx to build.\n", "moonx"),
      ("Delete `scripts/foo.mbtx`.\n", ".mbtx"),
      ("```shell\nmoon check\n```\n", "moon check"),
    ] {
    let failures = check_no_moonbit(bad.0)
    assert_true(failures.length() > 0, msg="expected failure for: \{bad.0}")
    assert_true(
      failures.iter().any(f => f.contains("line ") && f.contains(bad.1)),
      msg=failures.join("; "),
    )
  }
}

///|
test "coverage guard fails when an embedded skill file was not read by all three checks" {
  let sources = [
    ("skills/mission-control/SKILL.md", "# Skill\n"),
    ("skills/mission-control/references/extra.md", "# Extra\n"),
  ]
  assert_eq(
    unchecked_skill_files(
      sources,
      [
        "skills/mission-control/SKILL.md", "skills/mission-control/references/extra.md",
      ],
      ["skills/mission-control/SKILL.md"],
      [
        "skills/mission-control/SKILL.md", "skills/mission-control/references/extra.md",
      ],
    ),
    ["skills/mission-control/references/extra.md"],
  )
}

///|
async test "every file of each skill in the embedded factory bundle passes all three checks" {
  let sources = embedded_files()
  let all_paths : Array[String] = []
  for source in sources {
    for path in linked_repo_paths(source.1) {
      if !all_paths.contains(path) {
        all_paths.push(path)
      }
    }
  }
  let (version, cache) = load_repo_files(all_paths)
  let checked_commands : Array[String] = []
  let checked_links : Array[String] = []
  let checked_no_moonbit : Array[String] = []
  let failures : Array[String] = []
  for source in sources {
    let (path, content) = source
    checked_commands.push(path)
    for f in check_commands(content) {
      failures.push("\{path}: \{f}")
    }
    checked_links.push(path)
    for f in check_links(content, version, p => cache.get(p)) {
      failures.push("\{path}: \{f}")
    }
    checked_no_moonbit.push(path)
    for f in check_no_moonbit(content) {
      failures.push("\{path}: \{f}")
    }
  }
  assert_eq(
    unchecked_skill_files(
      sources, checked_commands, checked_links, checked_no_moonbit,
    ),
    [],
  )
  assert_true(checked_commands.contains("skills/mission-control/SKILL.md"))
  assert_eq(failures, [])
}

///|
/// Extract the lines of a level-2 Markdown section (`## <heading>`) up to the next `## ` heading.
fn section_lines(text : String, heading : String) -> Array[String]? {
  let target = "## \{heading}"
  let lines = text
    .split("\n")
    .map(l => l.trim_end(chars="\r").to_owned())
    .collect()
  let mut in_section = false
  let body : Array[String] = []
  for line in lines {
    if !in_section {
      if line.trim(chars=" \t") == target {
        in_section = true
      }
    } else if line.has_prefix("## ") {
      break
    } else {
      body.push(line)
    }
  }
  if in_section {
    Some(body)
  } else {
    None
  }
}

///|
/// Return the lowercase body of a Markdown list item line, or `None` if not a list item.
fn list_item_text(line : String) -> String? {
  let trimmed = line.trim_start(chars=" \t").to_owned()
  if trimmed.has_prefix("- ") ||
    trimmed.has_prefix("* ") ||
    trimmed.has_prefix("+ ") {
    return Some(trimmed[2:].trim_start(chars=" \t").to_owned().to_lower())
  }
  let mut i = 0
  while i < trimmed.length() &&
        trimmed.code_unit_at(i) >= 0x30 &&
        trimmed.code_unit_at(i) <= 0x39 {
    i += 1
  }
  if i > 0 &&
    i + 1 < trimmed.length() &&
    (trimmed.code_unit_at(i) == 0x2E || trimmed.code_unit_at(i) == 0x29) &&
    trimmed.code_unit_at(i + 1) == 0x20 {
    return Some(trimmed[i + 2:].trim_start(chars=" \t").to_owned().to_lower())
  }
  None
}

///|
test "mission-control factory flow section links to SOFTWARE_FACTORY.md and copies no checkpoint rules" {
  guard embedded_files()
    .iter()
    .find_first(entry => entry.0 == "skills/mission-control/SKILL.md")
    is Some((_, content)) else {
    fail("skills/mission-control/SKILL.md is missing from embedded_files()")
  }
  guard section_lines(content, "Factory flow") is Some(lines) else {
    fail("missing '## Factory flow' section")
  }
  let section = lines.join("\n")
  let links = extract_repo_links(section)
  assert_true(
    links
    .iter()
    .any(url => url.has_suffix("/SOFTWARE_FACTORY.md#stages-of-a-change")),
    msg="missing #stages-of-a-change link in Factory flow",
  )
  assert_true(
    links
    .iter()
    .any(url => url.has_suffix("/SOFTWARE_FACTORY.md#delivery-flows")),
    msg="missing #delivery-flows link in Factory flow",
  )
  for line in lines {
    if list_item_text(line) is Some(item) {
      assert_false(
        item.has_prefix("after") || item.has_prefix("before"),
        msg="Factory flow list item must not copy checkpoint timing rules: \{line}",
      )
    }
  }
}

///|
test "mission-control canonical frontmatter and all six wrappers have matching name and description" {
  let bundle = factory_bundle(selection(Agent::all()))
  guard bundle
    .files()
    .iter()
    .find_first(f => {
      f.path().text() == ".agents/skills/mission-control/SKILL.md"
    })
    is Some(canonical_file) else {
    fail(
      "canonical .agents/skills/mission-control/SKILL.md missing from bundle",
    )
  }
  let canonical_text = @utf8.decode(canonical_file.content())
  let canonical = frontmatter_values(canonical_text)
  assert_eq(canonical.0, Some(@yaml.Yaml::String("mission-control")))
  guard canonical.1 is Some(String(desc)) && !desc.trim().is_empty() else {
    fail("canonical mission-control skill description must be non-empty")
  }
  let mut wrappers = 0
  for file in bundle.files() {
    let path = file.path().text()
    if path.has_suffix("/skills/mission-control/SKILL.md") &&
      !path.has_prefix(".agents/") {
      wrappers += 1
      let wrapper = @utf8.decode(file.content())
      assert_eq(frontmatter_values(wrapper), canonical, msg=path)
      assert_true(
        wrapper.contains(
          "Read `.agents/skills/mission-control/SKILL.md` and follow it.",
        ),
        msg=path,
      )
    }
  }
  assert_eq(wrappers, 6)
}

///|
test "skill text checks reject unknown options, reference/tree links, uppercase MoonBit commands, and match GitHub heading slugs" {
  // Unknown option fails.
  let opt_failures = check_commands(
    "`mission-control-tools factory check --bogus`",
  )
  assert_true(
    opt_failures.iter().any(msg => msg.contains("unknown option '--bogus'")),
    msg=opt_failures.join("\n"),
  )
  // GitHub heading slug keeps `_`, non-ASCII letters, and strips inline link URLs.
  assert_eq(github_heading_slug("a_b"), "a_b")
  assert_eq(github_heading_slug("Caf\u{e9} rules"), "caf\u{e9}-rules")
  assert_eq(github_heading_slug("See [x](https://example.com)"), "see-x")
  // Reference links, autolinks, and /tree/ links are checked.
  let ref_text =
    #|[r]: https://github.com/moonrockz/mission-control/blob/main/nope.md
    #|See <https://github.com/moonrockz/mission-control/tree/tools-v0.2.0/docs>.
    #|
  let link_failures = check_links(ref_text, "0.2.0", _ => None)
  assert_true(link_failures.length() >= 2, msg=link_failures.join("\n"))
  // No-MoonBit check is case-insensitive.
  let mb_failures = check_no_moonbit("Run Moon build and MOONX on x.MBTX.")
  assert_true(mb_failures.length() >= 3, msg=mb_failures.join("\n"))
}
