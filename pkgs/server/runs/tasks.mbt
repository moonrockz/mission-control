// The count of the tasks of a change (spec "Tasks of a run").

///|
/// The path of the `tasks.md` file of a change, from the root of the
/// repository.
pub fn tasks_path(change : @app.ChangeName) -> String {
  "openspec/changes/\{change}/tasks.md"
}

///|
/// Counts the tasks of a change from the text of its `tasks.md`, or gives 0 of
/// 0 when the change has no `tasks.md` (`None`). A ticked task is a line that
/// starts with `- [x]` or `- [X]`, and an open task is a line that starts with
/// `- [ ]`, after the spaces at its start. A task in a list in a task thus
/// counts too.
pub fn count_tasks(
  change : @app.ChangeName,
  text : String?,
) -> @app.ChangeTasks {
  guard text is Some(text) else { return @app.ChangeTasks::no_file(change) }
  let mut ticked = 0
  let mut open = 0
  for line in text.split("\n") {
    let line = line.trim()
    if line.has_prefix("- [x]") || line.has_prefix("- [X]") {
      ticked += 1
    } else if line.has_prefix("- [ ]") {
      open += 1
    }
  }
  // Both counts are 0 or more, so the tasks are correct.
  @app.ChangeTasks::ChangeTasks(change, ticked~, total=ticked + open) catch {
    InvalidChangeTasks(..) => @app.ChangeTasks::no_file(change)
  }
}
