///|
/// Splits the first whitespace-delimited word (`' '` or `'\t'`) of `raw` as a
/// `TaskNumber` only when it parses as a valid `TaskNumber` and non-empty text
/// follows it (PROJ-1 / TASK-1).
fn split_task_number(raw : String) -> (TaskNumber?, String) {
  let trimmed = raw.trim(chars=" \t").to_owned()
  let mut sep : Int32? = None
  for i = 0; i < trimmed.length(); i = i + 1 {
    let cu = trimmed[i]
    if cu == ' ' || cu == '\t' {
      sep = Some(i)
      break
    }
  }
  match sep {
    Some(idx) => {
      let head = trimmed[:idx].to_owned()
      let tail = trimmed[idx + 1:].trim(chars=" \t").to_owned()
      if tail.is_empty() {
        return (None, trimmed)
      }
      try TaskNumber(head) catch {
        _ => (None, trimmed)
      } noraise {
        n => (Some(n), tail)
      }
    }
    None => (None, trimmed)
  }
}

///|
fn part_start_offset(part : @view.Part) -> Int32? {
  match part.selector() {
    TextSpan(r) => Some(r.start())
    Scheme(_, _) => None
  }
}

///|
fn openspec_task_fact_key(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("invalid built-in task fact key: \{name}")
  }
}

///|
/// Projects the `TaskGroup` list of a `tasks.md` document solely from the
/// built-in trusted facts (`task-done`, `task-text`) and level-2 sections of
/// its resource view (PROJ-1 / TASK-1).
pub fn task_groups_of_view(
  view : @view.ResourceView,
  text : @text.DocumentText,
) -> ReadOnlyArray[TaskGroup] {
  let trusted = view.trusted_by(BuiltIn)
  let done_key = openspec_task_fact_key("task-done")
  let text_key = openspec_task_fact_key("task-text")

  // 1. Collect level-2 sections in outline order with their start offsets.
  let sections : Array[(Int32, String)] = []
  for part in trusted.outline().all_parts() {
    if part.kind() == Section(level=2) {
      if part_start_offset(part) is Some(start) {
        sections.push((start, part.title().unwrap_or("")))
      }
    }
  }

  // 2. Collect trusted `task-done` range facts and pair each with any
  //    `task-text` fact on the exact same (part, range).
  let task_entries : Array[(Int32, Task)] = []
  for part in trusted.outline().all_parts() {
    let key = part.key()
    let done_ranges = trusted.ranges_in(key, done_key)
    if done_ranges.is_empty() {
      continue
    }
    let text_ranges = trusted.ranges_in(key, text_key)
    let text_by_range : Map[@text.TextRange, String] = Map([])
    for pair in text_ranges {
      if !text_by_range.contains(pair.0) {
        text_by_range[pair.0] = pair.1
      }
    }
    let seen_ranges : Map[@text.TextRange, Unit] = Map([])
    for pair in done_ranges {
      let range = pair.0
      if seen_ranges.contains(range) {
        continue
      }
      let done = match pair.1 {
        "true" => true
        "false" => false
        _ => continue
      }
      seen_ranges[range] = ()
      let line_1based = (text.line_column_of(range.start()).line catch {
          _ => 0
        }) +
        1
      let raw_text = text_by_range.get(range).unwrap_or("")
      let (number, label) = split_task_number(raw_text)
      task_entries.push(
        (range.start(), { number, text: label, done, line: line_1based, }),
      )
    }
  }
  task_entries.sort_by((a, b) => a.0.compare(b.0))

  // 3. Assign each task to the last level-2 section starting at or before it,
  //    or to a leading headingless group when before the first level-2 section.
  let leading : Array[Task] = []
  let sec_tasks : Array[Array[Task]] = sections.map(_ => [])
  for entry in task_entries {
    let (start, task) = entry
    let mut target_sec : Int32? = None
    for idx = 0; idx < sections.length(); idx = idx + 1 {
      if sections[idx].0 <= start {
        target_sec = Some(idx)
      } else {
        break
      }
    }
    match target_sec {
      Some(idx) => sec_tasks[idx].push(task)
      None => leading.push(task)
    }
  }

  let groups : Array[TaskGroup] = []
  if !leading.is_empty() {
    groups.push({ heading: None, tasks: frozen(leading), })
  }
  for idx = 0; idx < sections.length(); idx = idx + 1 {
    groups.push({
      heading: Some(sections[idx].1),
      tasks: frozen(sec_tasks[idx]),
    })
  }
  frozen(groups)
}
