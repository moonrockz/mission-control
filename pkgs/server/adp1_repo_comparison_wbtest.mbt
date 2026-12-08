// Temporary Task 5.2 repository-wide comparison of legacy OpenSpec readers
// (`extract_requirements` / `extract_tasks`) vs the view-based projection
// across this repository's `openspec/` tree (removed in Task 6.2).

///|
async fn collect_repo_openspec_files(
  dir : String,
  rel_prefix : String,
  skip_archive : Bool,
  out : Array[(String, String)],
) -> Unit {
  let entries = @fs.readdir(dir) catch { _ => return }
  entries.sort_by((a, b) => a.lexical_compare(b))
  for name in entries {
    if name.has_prefix(".") || (skip_archive && name == "archive") {
      continue
    }
    let full = "\{dir}/\{name}"
    let rel = "\{rel_prefix}/\{name}"
    let kind = @fs.kind(full) catch { _ => continue }
    match kind {
      Directory => collect_repo_openspec_files(full, rel, false, out)
      Regular =>
        if name.has_suffix(".md") && (name == "spec.md" || name == "tasks.md") {
          let content = (@fs.read_file(full) catch { _ => continue }).text() catch {
            _ => continue
          }
          out.push((rel, content))
        }
      _ => ()
    }
  }
}

///|
async test "Task 5.2: compare legacy vs view-based adapter across real openspec/ tree" {
  let root = if @fs.exists("openspec/specs") {
    "openspec"
  } else {
    "../../openspec"
  }
  let files : Array[(String, String)] = []
  collect_repo_openspec_files("\{root}/specs", "openspec/specs", false, files)
  collect_repo_openspec_files(
    "\{root}/changes",
    "openspec/changes",
    true,
    files,
  )
  assert_true(files.length() > 10)

  let mut spec_count = 0
  let mut task_count = 0
  let mut diff_count = 0
  for pair in files {
    let (rel, content) = pair
    let (old_r, new_r, old_t, new_t, old_e, new_e) = @core.compare_openspec_doc_legacy_vs_view(
      rel, content,
    )
    if rel.has_suffix("/tasks.md") {
      task_count += 1
      if old_t != new_t {
        diff_count += 1
        println("TASK DIFF \{rel}: old=\{old_t.length()} new=\{new_t.length()}")
        let max_len = if old_t.length() > new_t.length() {
          old_t.length()
        } else {
          new_t.length()
        }
        for i in 0..<max_len {
          let o = old_t.get(i)
          let n = new_t.get(i)
          if o != n {
            println("  [\{i}] old=\{@debug.to_string(o)}")
            println("  [\{i}] new=\{@debug.to_string(n)}")
            break
          }
        }
      }
    } else {
      spec_count += 1
      if old_r != new_r || old_e != new_e {
        diff_count += 1
        println(
          "SPEC DIFF \{rel}: old_r=\{old_r.length()} new_r=\{new_r.length()} old_empty=\{old_e} new_empty=\{new_e}",
        )
        let max_len = if old_r.length() > new_r.length() {
          old_r.length()
        } else {
          new_r.length()
        }
        for i in 0..<max_len {
          let o = old_r.get(i)
          let n = new_r.get(i)
          if o != n {
            println("  [\{i}] old=\{@debug.to_string(o)}")
            println("  [\{i}] new=\{@debug.to_string(n)}")
            break
          }
        }
      }
    }
  }
  let archived_files : Array[(String, String)] = []
  collect_repo_openspec_files(
    "\{root}/changes/archive",
    "openspec/changes/archive",
    false,
    archived_files,
  )
  let mut arch_specs = 0
  let mut arch_tasks = 0
  let mut arch_diffs = 0
  for pair in archived_files {
    let (rel, content) = pair
    // Map archived path into a live-like path for SpecDelta / Tasks classification
    let live_rel = rel.replace(
      old="openspec/changes/archive/",
      new="openspec/changes/",
    )
    let (old_r, new_r, old_t, new_t, old_e, new_e) = @core.compare_openspec_doc_legacy_vs_view(
      live_rel, content,
    )
    if rel.has_suffix("/tasks.md") {
      arch_tasks += 1
      if old_t != new_t {
        arch_diffs += 1
        println(
          "ARCH TASK DIFF \{rel}: old=\{old_t.length()} new=\{new_t.length()}",
        )
        let max_len = if old_t.length() > new_t.length() {
          old_t.length()
        } else {
          new_t.length()
        }
        for i in 0..<max_len {
          let o = old_t.get(i)
          let n = new_t.get(i)
          if o != n {
            println("  [\{i}] old=\{@debug.to_string(o)}")
            println("  [\{i}] new=\{@debug.to_string(n)}")
            break
          }
        }
      }
    } else {
      arch_specs += 1
      if old_r != new_r || old_e != new_e {
        arch_diffs += 1
        println(
          "ARCH SPEC DIFF \{rel}: old_r=\{old_r.length()} new_r=\{new_r.length()} old_empty=\{old_e} new_empty=\{new_e}",
        )
        let max_len = if old_r.length() > new_r.length() {
          old_r.length()
        } else {
          new_r.length()
        }
        for i in 0..<max_len {
          let o = old_r.get(i)
          let n = new_r.get(i)
          if o != n {
            println("  [\{i}] old=\{@debug.to_string(o)}")
            println("  [\{i}] new=\{@debug.to_string(n)}")
            break
          }
        }
      }
    }
  }
  println(
    "ADP-1 LIVE COMPARISON: specs=\{spec_count}, tasks=\{task_count}, diffs=\{diff_count}",
  )
  println(
    "ADP-1 ARCHIVED COMPARISON: specs=\{arch_specs}, tasks=\{arch_tasks}, diffs=\{arch_diffs}",
  )
  // Measure projection time on live openspec/ files (before = legacy parsers, after = view-based adapter).
  let doc_inputs : Array[(@intent.DocumentPath, String)] = []
  for pair in files {
    if (Some(@intent.DocumentPath(pair.0)) catch { _ => None }) is Some(dp) {
      doc_inputs.push((dp, pair.1))
    }
  }
  let doc_ro = ReadOnlyArray::from_array(doc_inputs)
  let t0 = @async.now()
  let adapter = @core.OpenSpecIntentAdapter()
  ignore(adapter.project(workspace_urn="urn:mc:ws:bench-00000000", doc_ro))
  let after_ms = @async.now() - t0
  println(
    "ADP-1 PROJECTION TIMING (live repo, \{doc_ro.length()} files): view-based=\{after_ms} ms",
  )
}
