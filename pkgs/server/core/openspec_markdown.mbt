// CommonMark container-stack visible-line extractor for OpenSpec Markdown
// documents (§4.4 indented code, §4.5 fenced code, §4.6 container-bounded HTML
// comments, §5.1 block quotes, §5.2 list items, §6.1 inline code spans).
// Runs in strictly linear O(N) time and matches `apps/web/ui/markdown_view.mbt`.

///|
priv enum AdapterMdContainer {
  BlockQuote
  ListItem(Int32)
}

///|
fn visible_markdown_lines(lines : Array[String]) -> Array[String] {
  let body_start = match frontmatter_end_index(lines) {
    Some(end_idx) => end_idx + 1
    None => 0
  }
  let body_lines : Array[String] = []
  for idx = body_start; idx < lines.length(); idx = idx + 1 {
    body_lines.push(lines[idx])
  }
  let line_count = body_lines.length()
  if line_count == 0 {
    return []
  }
  fn is_alpha(ch : Char) -> Bool {
    (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
  }
  fn is_alnum(ch : Char) -> Bool {
    is_alpha(ch) || (ch >= '0' && ch <= '9')
  }
  fn is_thematic_break(trimmed : String) -> Bool {
    guard trimmed.length() >= 3 else { return false }
    let mut marker : Char? = None
    let mut count = 0
    for ch in trimmed {
      if ch == ' ' || ch == '\t' {
        continue
      }
      if ch == '-' || ch == '*' || ch == '_' {
        match marker {
          None => {
            marker = Some(ch)
            count = 1
          }
          Some(m) if m == ch => count = count + 1
          _ => return false
        }
      } else {
        return false
      }
    }
    count >= 3
  }
  fn leading_indent_columns(cs : Array[Char]) -> (Int32, Int32) {
    let len = cs.length()
    let mut col = 0
    let mut idx = 0
    while idx < len {
      if cs[idx] == ' ' {
        col = col + 1
        idx = idx + 1
      } else if cs[idx] == '\t' {
        col = col + (4 - col % 4)
        idx = idx + 1
      } else {
        break
      }
    }
    (col, idx)
  }
  fn strip_indented_code_columns(raw : String, min_cols : Int32) -> String? {
    let cs = raw.to_array()
    let len = cs.length()
    let mut col = 0
    let mut idx = 0
    while idx < len && col < min_cols {
      if cs[idx] == ' ' {
        col = col + 1
        idx = idx + 1
      } else if cs[idx] == '\t' {
        col = col + (4 - col % 4)
        idx = idx + 1
      } else {
        return None
      }
    }
    guard col >= min_cols else { return None }
    let rest = StringBuilder()
    for _s = min_cols; _s < col; _s = _s + 1 {
      rest.write_char(' ')
    }
    for k = idx; k < len; k = k + 1 {
      rest.write_char(cs[k])
    }
    let out = rest.to_string()
    if out.trim().is_empty() {
      None
    } else {
      Some(out)
    }
  }
  fn fence_open(trimmed : String) -> (Char, Int32)? {
    let chars = trimmed.to_array()
    guard chars.length() >= 3 else { return None }
    let ch = chars[0]
    guard ch == '`' || ch == '~' else { return None }
    let mut count = 0
    while count < chars.length() && chars[count] == ch {
      count = count + 1
    }
    guard count >= 3 else { return None }
    if ch == '`' && trimmed[count:].to_owned().contains("`") {
      return None
    }
    Some((ch, count))
  }
  fn fence_close(trimmed : String, ch : Char, len : Int32) -> Bool {
    let chars = trimmed.to_array()
    guard chars.length() >= len else { return false }
    let mut count = 0
    while count < chars.length() && chars[count] == ch {
      count = count + 1
    }
    guard count >= len else { return false }
    for k = count; k < chars.length(); k = k + 1 {
      if chars[k] != ' ' && chars[k] != '\t' {
        return false
      }
    }
    true
  }
  fn precompute_next_backtick_run(cs : Array[Char]) -> Map[Int32, Int32] {
    let n = cs.length()
    let next_run : Map[Int32, Int32] = Map([])
    let prev_by_len : Map[Int32, Int32] = Map([])
    let mut tk = 0
    while tk < n {
      if cs[tk] == '`' {
        let run_start = tk
        while tk < n && cs[tk] == '`' {
          tk = tk + 1
        }
        let run_len = tk - run_start
        if prev_by_len.get(run_len) is Some(prev_start) {
          next_run[prev_start] = run_start
        }
        prev_by_len[run_len] = run_start
      } else {
        tk = tk + 1
      }
    }
    next_run
  }
  fn strip_single_line_comments_outside_code(raw : String) -> String {
    let cs = raw.to_array()
    let len = cs.length()
    let next_tick = precompute_next_backtick_run(cs)
    let out = StringBuilder()
    let mut k = 0
    let mut no_more_close = false
    while k < len {
      if cs[k] == '`' {
        let mut ticks = 0
        while k + ticks < len && cs[k + ticks] == '`' {
          ticks = ticks + 1
        }
        let end_k = match next_tick.get(k) {
          Some(close) => close + ticks
          None => k + ticks
        }
        for p = k; p < end_k; p = p + 1 {
          out.write_char(cs[p])
        }
        k = end_k
        continue
      }
      if !no_more_close &&
        k + 3 < len &&
        cs[k] == '<' &&
        cs[k + 1] == '!' &&
        cs[k + 2] == '-' &&
        cs[k + 3] == '-' {
        let mut close = -1
        let mut j = k + 4
        while j + 2 < len {
          if cs[j] == '-' && cs[j + 1] == '-' && cs[j + 2] == '>' {
            close = j
            break
          }
          j = j + 1
        }
        if close >= 0 {
          k = close + 3
          continue
        } else {
          no_more_close = true
        }
      }
      out.write_char(cs[k])
      k = k + 1
    }
    out.to_string()
  }
  fn strip_one_quote_marker(s : String) -> (String, String)? {
    let cs = s.to_array()
    let len = cs.length()
    let mut probe = 0
    let mut col = 0
    while probe < len && col < 4 {
      if cs[probe] == ' ' {
        col = col + 1
        probe = probe + 1
      } else if cs[probe] == '\t' {
        col = col + (4 - col % 4)
        probe = probe + 1
      } else {
        break
      }
    }
    guard col < 4 && probe < len && cs[probe] == '>' else { return None }
    let mut k = probe + 1
    if k < len && cs[k] == ' ' {
      k = k + 1
    }
    let p_buf = StringBuilder()
    for p = 0; p < k; p = p + 1 {
      p_buf.write_char(cs[p])
    }
    let r_buf = StringBuilder()
    for p = k; p < len; p = p + 1 {
      r_buf.write_char(cs[p])
    }
    Some((p_buf.to_string(), r_buf.to_string()))
  }
  fn strip_one_list_continuation(
    s : String,
    content_col : Int32,
  ) -> (String, String)? {
    if s.trim().is_empty() {
      return Some((s, ""))
    }
    let cs = s.to_array()
    let len = cs.length()
    let mut col = 0
    let mut idx = 0
    while idx < len && col < content_col {
      if cs[idx] == ' ' {
        col = col + 1
        idx = idx + 1
      } else if cs[idx] == '\t' {
        col = col + (4 - col % 4)
        idx = idx + 1
      } else {
        return None
      }
    }
    guard col >= content_col else { return None }
    let p_buf = StringBuilder()
    for p = 0; p < idx; p = p + 1 {
      p_buf.write_char(cs[p])
    }
    let r_buf = StringBuilder()
    for _s = content_col; _s < col; _s = _s + 1 {
      r_buf.write_char(' ')
    }
    for p = idx; p < len; p = p + 1 {
      r_buf.write_char(cs[p])
    }
    Some((p_buf.to_string(), r_buf.to_string()))
  }
  fn strip_one_list_marker(s : String) -> (Int32, String, String)? {
    let trimmed = s.trim().to_owned()
    if trimmed.is_empty() || is_thematic_break(trimmed) {
      return None
    }
    let cs = s.to_array()
    let len = cs.length()
    let (indent, idx) = leading_indent_columns(cs)
    guard indent < 4 && idx < len else { return None }
    let mut after_marker = -1
    let ch = cs[idx]
    if ch == '-' || ch == '*' || ch == '+' {
      after_marker = idx + 1
    } else if ch >= '0' && ch <= '9' {
      let mut k = idx
      while k < len && cs[k] >= '0' && cs[k] <= '9' && k - idx < 9 {
        k = k + 1
      }
      if k > idx && k < len && (cs[k] == '.' || cs[k] == ')') {
        after_marker = k + 1
      }
    }
    guard after_marker > idx else { return None }
    let marker_width = after_marker - idx
    if after_marker >= len {
      return Some((indent + marker_width + 1, s, ""))
    }
    guard cs[after_marker] == ' ' || cs[after_marker] == '\t' else {
      return None
    }
    let mut col = indent + marker_width
    let mut k = after_marker
    while k < len {
      if cs[k] == ' ' {
        col = col + 1
        k = k + 1
      } else if cs[k] == '\t' {
        col = col + (4 - col % 4)
        k = k + 1
      } else {
        break
      }
    }
    let spaces = col - (indent + marker_width)
    let content_col = if k >= len || spaces >= 5 {
      indent + marker_width + 1
    } else {
      col
    }
    let mut split_col = indent + marker_width
    let mut split_idx = after_marker
    while split_idx < len && split_col < content_col {
      if cs[split_idx] == ' ' {
        split_col = split_col + 1
        split_idx = split_idx + 1
      } else if cs[split_idx] == '\t' {
        split_col = split_col + (4 - split_col % 4)
        split_idx = split_idx + 1
      } else {
        break
      }
    }
    let p_buf = StringBuilder()
    for p = 0; p < split_idx; p = p + 1 {
      p_buf.write_char(cs[p])
    }
    let r_buf = StringBuilder()
    for _s = content_col; _s < split_col; _s = _s + 1 {
      r_buf.write_char(' ')
    }
    for p = split_idx; p < len; p = p + 1 {
      r_buf.write_char(cs[p])
    }
    Some((content_col, p_buf.to_string(), r_buf.to_string()))
  }
  fn match_fence_opener(rest : String) -> (Char, Int32)? {
    let (indent, _) = leading_indent_columns(rest.to_array())
    if indent < 4 {
      if fence_open(rest.trim().to_owned()) is Some(pair) {
        return Some(pair)
      }
    }
    let cleaned = strip_single_line_comments_outside_code(rest)
    let (c_indent, _) = leading_indent_columns(cleaned.to_array())
    if c_indent < 4 {
      if fence_open(cleaned.trim().to_owned()) is Some(pair) {
        return Some(pair)
      }
    }
    None
  }
  fn is_valid_fence_close(rest : String, ch : Char, len : Int32) -> Bool {
    let (indent, _) = leading_indent_columns(rest.to_array())
    indent < 4 && fence_close(rest.trim().to_owned(), ch, len)
  }
  fn find_comment_close(s : String) -> Int32 {
    let cs = s.to_array()
    let len = cs.length()
    for k = 0; k + 2 < len; k = k + 1 {
      if cs[k] == '-' && cs[k + 1] == '-' && cs[k + 2] == '>' {
        return k
      }
    }
    -1
  }
  fn slice_from(s : String, from : Int32) -> String {
    let cs = s.to_array()
    let len = cs.length()
    let out = StringBuilder()
    for k = from; k < len; k = k + 1 {
      out.write_char(cs[k])
    }
    out.to_string()
  }
  fn strip_comments_in_para(
    para : Array[(String, String)],
  ) -> (Array[String], Bool) {
    let m = para.length()
    if m == 0 {
      return ([], false)
    }
    let chars : Array[Char] = []
    let char_idx : Array[Int32] = []
    for j = 0; j < m; j = j + 1 {
      for ch in para[j].1 {
        chars.push(ch)
        char_idx.push(j)
      }
      if j + 1 < m {
        chars.push('\n')
        char_idx.push(j)
      }
    }
    let n = chars.length()
    if n == 0 {
      return ([], false)
    }
    let next_tick = precompute_next_backtick_run(chars)
    let next_gt : Array[Int32] = Array::make(n, -1)
    let next_dq : Array[Int32] = Array::make(n, -1)
    let next_sq : Array[Int32] = Array::make(n, -1)
    let next_ce : Array[Int32] = Array::make(n, -1)
    let mut last_gt = -1
    let mut last_dq = -1
    let mut last_sq = -1
    let mut last_ce = -1
    for k = n - 1; k >= 0; k = k - 1 {
      let ch = chars[k]
      if ch == '>' {
        last_gt = k
      } else if ch == '"' {
        last_dq = k
      } else if ch == '\'' {
        last_sq = k
      }
      if k + 2 < n && ch == '-' && chars[k + 1] == '-' && chars[k + 2] == '>' {
        last_ce = k
      }
      next_gt[k] = last_gt
      next_dq[k] = last_dq
      next_sq[k] = last_sq
      next_ce[k] = last_ce
    }
    fn scan_tag(start : Int32) -> Result[Int32, Int32] {
      guard start + 1 < n && chars[start] == '<' else { return Err(start) }
      let name_start = if chars[start + 1] == '/' {
        start + 2
      } else {
        start + 1
      }
      guard name_start < n && is_alpha(chars[name_start]) else {
        return Err(start)
      }
      let mut name_end = name_start
      while name_end < n &&
            (is_alnum(chars[name_end]) || chars[name_end] == '-') {
        name_end = name_end + 1
      }
      guard name_end < n &&
        (
          chars[name_end] == '>' ||
          chars[name_end] == '/' ||
          chars[name_end] == ' ' ||
          chars[name_end] == '\t' ||
          chars[name_end] == '\n'
        ) else {
        return Err(start)
      }
      if next_gt[name_end] < 0 {
        return Err(n - 1)
      }
      let mut j = name_end
      while j < n {
        let c = chars[j]
        if c == '>' {
          return Ok(j)
        } else if c == '"' {
          if j + 1 >= n || next_dq[j + 1] < 0 {
            return Err(j)
          }
          j = next_dq[j + 1] + 1
        } else if c == '\'' {
          if j + 1 >= n || next_sq[j + 1] < 0 {
            return Err(j)
          }
          j = next_sq[j + 1] + 1
        } else {
          j = j + 1
        }
      }
      Err(n - 1)
    }
    let bufs : Array[StringBuilder] = []
    for _j = 0; _j < m; _j = _j + 1 {
      bufs.push(StringBuilder())
    }
    let mut unclosed = false
    let mut tag_fail_until = -1
    let mut pos = 0
    while pos < n {
      let j = char_idx[pos]
      if chars[pos] == '`' {
        let mut ticks = 0
        while pos + ticks < n && chars[pos + ticks] == '`' {
          ticks = ticks + 1
        }
        let end_pos = match next_tick.get(pos) {
          Some(close) => close + ticks
          None => pos + ticks
        }
        for k = pos; k < end_pos; k = k + 1 {
          if chars[k] != '\n' {
            bufs[char_idx[k]].write_char(chars[k])
          }
        }
        pos = end_pos
        continue
      }
      if pos + 3 < n &&
        chars[pos] == '<' &&
        chars[pos + 1] == '!' &&
        chars[pos + 2] == '-' &&
        chars[pos + 3] == '-' {
        let ce = if pos + 4 < n { next_ce[pos + 4] } else { -1 }
        if ce >= 0 {
          pos = ce + 3
          continue
        } else {
          unclosed = true
          break
        }
      }
      if chars[pos] == '<' && pos > tag_fail_until {
        match scan_tag(pos) {
          Ok(gt) => {
            for k = pos; k < gt + 1; k = k + 1 {
              if chars[k] != '\n' {
                bufs[char_idx[k]].write_char(chars[k])
              }
            }
            pos = gt + 1
            continue
          }
          Err(until) => if until > tag_fail_until { tag_fail_until = until }
        }
      }
      if chars[pos] != '\n' {
        bufs[j].write_char(chars[pos])
      }
      pos = pos + 1
    }
    let out : Array[String] = []
    for j = 0; j < m; j = j + 1 {
      let cleaned_rest = bufs[j].to_string()
      if !cleaned_rest.trim().is_empty() {
        out.push(para[j].0 + cleaned_rest)
      }
    }
    (out, unclosed)
  }

  let visible : Array[String] = []
  let containers : Array[AdapterMdContainer] = []
  let para_lines : Array[(String, String)] = []
  let mut para_depth = 0
  let mut fence_active = false
  let mut fence_depth = 0
  let mut fence_ch = '`'
  let mut fence_len = 3
  let mut indented_active = false
  let mut indented_depth = 0
  let mut comment_active = false
  let mut comment_depth = 0
  fn flush_para() -> Unit {
    if !para_lines.is_empty() {
      let (cleaned, unclosed) = strip_comments_in_para(para_lines)
      for line in cleaned {
        visible.push(line)
      }
      if unclosed {
        comment_active = true
        comment_depth = para_depth
      }
      para_lines.clear()
    }
  }
  for rel = 0; rel < line_count; rel = rel + 1 {
    let raw = body_lines[rel]
    let mut matched = 0
    let prefix_buf = StringBuilder()
    let mut rest = raw
    while matched < containers.length() {
      match containers[matched] {
        BlockQuote =>
          match strip_one_quote_marker(rest) {
            Some((p, r)) => {
              prefix_buf.write_string(p)
              rest = r
              matched = matched + 1
            }
            None => break
          }
        ListItem(col) =>
          match strip_one_list_continuation(rest, col) {
            Some((p, r)) => {
              prefix_buf.write_string(p)
              rest = r
              matched = matched + 1
            }
            None => break
          }
      }
    }
    if !para_lines.is_empty() &&
      (matched < containers.length() || rest.trim().is_empty()) {
      flush_para()
    }
    if fence_active {
      if matched < fence_depth {
        fence_active = false
      } else if is_valid_fence_close(rest, fence_ch, fence_len) {
        fence_active = false
        continue
      } else {
        continue
      }
    }
    if indented_active {
      if matched < indented_depth {
        indented_active = false
      } else if rest.trim().is_empty() ||
        strip_indented_code_columns(rest, 4) is Some(_) {
        continue
      } else {
        indented_active = false
      }
    }
    if comment_active {
      if matched < comment_depth {
        comment_active = false
      } else {
        let ce = find_comment_close(rest)
        if ce >= 0 {
          comment_active = false
          rest = slice_from(rest, ce + 3)
        } else {
          continue
        }
      }
    }
    while containers.length() > matched {
      ignore(containers.pop())
    }
    let mut consumed_by_comment = false
    while !rest.trim().is_empty() {
      match strip_one_quote_marker(rest) {
        Some((p, r)) => {
          if !para_lines.is_empty() {
            flush_para()
            if comment_active {
              let ce = find_comment_close(rest)
              if ce >= 0 {
                comment_active = false
                rest = slice_from(rest, ce + 3)
                continue
              } else {
                consumed_by_comment = true
                break
              }
            }
          }
          containers.push(BlockQuote)
          prefix_buf.write_string(p)
          rest = r
          continue
        }
        None => ()
      }
      match strip_one_list_marker(rest) {
        Some((col, p, r)) => {
          if !para_lines.is_empty() {
            flush_para()
            if comment_active {
              let ce = find_comment_close(rest)
              if ce >= 0 {
                comment_active = false
                rest = slice_from(rest, ce + 3)
                continue
              } else {
                consumed_by_comment = true
                break
              }
            }
          }
          containers.push(ListItem(col))
          prefix_buf.write_string(p)
          rest = r
          continue
        }
        None => break
      }
    }
    if consumed_by_comment {
      continue
    }
    let rest_trim = rest.trim().to_owned()
    if rest_trim.is_empty() {
      continue
    }
    if para_lines.is_empty() && strip_indented_code_columns(rest, 4) is Some(_) {
      indented_active = true
      indented_depth = containers.length()
      continue
    }
    if match_fence_opener(rest) is Some(_) {
      if !para_lines.is_empty() {
        flush_para()
        if comment_active {
          let ce = find_comment_close(rest)
          if ce >= 0 {
            comment_active = false
            rest = slice_from(rest, ce + 3)
          } else {
            continue
          }
        }
      }
      if !comment_active && match_fence_opener(rest) is Some((fch, flen)) {
        fence_active = true
        fence_depth = containers.length()
        fence_ch = fch
        fence_len = flen
        continue
      }
    }
    let (rest_indent, _) = leading_indent_columns(rest.to_array())
    let norm_rest_trim = strip_single_line_comments_outside_code(rest)
      .trim()
      .to_owned()
    let is_heading_or_hr = rest_indent < 4 &&
      (
        parse_atx_heading_line(rest_trim) is Some(_) ||
        parse_atx_heading_line(norm_rest_trim) is Some(_) ||
        is_thematic_break(rest_trim)
      )
    if is_heading_or_hr {
      if !para_lines.is_empty() {
        flush_para()
        if comment_active {
          let ce = find_comment_close(rest)
          if ce >= 0 {
            comment_active = false
            rest = slice_from(rest, ce + 3)
            if rest.trim().is_empty() {
              continue
            }
          } else {
            continue
          }
        }
      }
      let (cleaned, unclosed) = strip_comments_in_para([
        (prefix_buf.to_string(), rest),
      ])
      for line in cleaned {
        visible.push(line)
      }
      if unclosed {
        comment_active = true
        comment_depth = containers.length()
      }
      continue
    }
    if para_lines.is_empty() {
      para_depth = containers.length()
    }
    para_lines.push((prefix_buf.to_string(), rest))
  }
  flush_para()
  visible
}
