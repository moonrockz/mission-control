///|
/// Pure evaluation, NUL-delimited Git output parsers, and two-set longest-prefix
/// drift classification for `mission-control-tools port`.

///|
let specs_prefix : String = "openspec/specs/"

///|
let spec_suffix : String = "/spec.md"

///|
/// Parse NUL-delimited output of `git ls-tree -r -z --name-only <commit> -- openspec/specs`
/// into a sorted unique list of `CapabilityId`s for every path matching
/// `openspec/specs/<capability>/spec.md`. Files directly under `openspec/specs/`
/// (such as `openspec/specs/.gitkeep`) and non-`spec.md` files are ignored.
pub fn parse_ls_tree_capabilities_z(
  raw : String,
) -> ReadOnlyArray[CapabilityId] raise ManifestError {
  let seen : Map[String, CapabilityId] = Map([])
  for entry in raw.split("\u{0}") {
    let path = entry.to_owned()
    if !path.has_prefix(specs_prefix) {
      continue
    }
    let rel = path[specs_prefix.length():].to_owned()
    if !rel.has_suffix(spec_suffix) {
      continue
    }
    let cap_text = rel[:rel.length() - spec_suffix.length()].to_owned()
    let cap = CapabilityId(cap_text)
    seen[cap.text()] = cap
  }
  let out : Array[CapabilityId] = seen.values().collect()
  out.sort_by((a, b) => a.lexical_compare(b))
  ReadOnlyArray::from_array(out)
}

///|
/// Parse NUL-delimited output of `git diff --name-only --no-renames -z ...` into
/// non-empty path strings, preserving exact bytes/characters without quoting.
pub fn parse_diff_paths_z(raw : String) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  for entry in raw.split("\u{0}") {
    let path = entry.to_owned()
    if !path.is_empty() {
      out.push(path)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Classify changed paths under `openspec/specs/` into sorted unique `DriftEntry` values
/// using the two capability sets (`pinned_caps` at `source.commit` and `compared_caps` at
/// `--compare`).
///
/// For each changed path under `openspec/specs/`, matches the longest capability `cap` in
/// `pinned_caps ∪ compared_caps` where `<rest>` starts with `<cap>/`. Changed paths that
/// match no capability in the union are ignored. `DriftKind` is determined purely from
/// set membership:
/// - `Added`: `cap ∉ pinned_caps` and `cap ∈ compared_caps`
/// - `Deleted`: `cap ∈ pinned_caps` and `cap ∉ compared_caps`
/// - `Modified`: `cap ∈ pinned_caps` and `cap ∈ compared_caps`
pub fn classify_drift(
  pinned_caps : ReadOnlyArray[CapabilityId],
  compared_caps : ReadOnlyArray[CapabilityId],
  changed_paths : ReadOnlyArray[String],
) -> ReadOnlyArray[DriftEntry] {
  let pinned_set : Map[String, Bool] = Map([])
  let compared_set : Map[String, Bool] = Map([])
  let union_map : Map[String, CapabilityId] = Map([])
  for cap in pinned_caps {
    let key = cap.text()
    pinned_set[key] = true
    union_map[key] = cap
  }
  for cap in compared_caps {
    let key = cap.text()
    compared_set[key] = true
    union_map[key] = cap
  }
  let union_caps : Array[CapabilityId] = union_map.values().collect()
  // Sort longest path first so the first prefix match is always the longest match.
  union_caps.sort_by((a, b) => {
    let len_cmp = b.text().length().compare(a.text().length())
    if len_cmp != 0 {
      len_cmp
    } else {
      a.lexical_compare(b)
    }
  })
  let matched : Map[String, CapabilityId] = Map([])
  for path in changed_paths {
    if !path.has_prefix(specs_prefix) {
      continue
    }
    let rel = path[specs_prefix.length():].to_owned()
    for cap in union_caps {
      let prefix = "\{cap.text()}/"
      if rel.has_prefix(prefix) {
        matched[cap.text()] = cap
        break
      }
    }
  }
  let matched_caps : Array[CapabilityId] = matched.values().collect()
  matched_caps.sort_by((a, b) => a.lexical_compare(b))
  let out : Array[DriftEntry] = []
  for cap in matched_caps {
    let key = cap.text()
    let in_pinned = pinned_set.contains(key)
    let in_compared = compared_set.contains(key)
    let change : DriftKind = match (in_pinned, in_compared) {
      (false, true) => Added
      (true, false) => Deleted
      (true, true) => Modified
      // Unreachable: `cap` was drawn from `pinned_caps ∪ compared_caps`.
      (false, false) => Modified
    }
    out.push(DriftEntry(capability=cap, change~))
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Return capability entries sorted lexically by `source`.
fn sorted_entries(manifest : PortManifest) -> ReadOnlyArray[ParityEntry] {
  let out : Array[ParityEntry] = manifest.capabilities().iter().collect()
  out.sort_by((a, b) => a.source().lexical_compare(b.source()))
  ReadOnlyArray::from_array(out)
}

///|
/// Collect `MissingTargetSpec` problems for `ported` and `partial` entries whose
/// target spec is absent from `present_target_specs`.
fn collect_missing_target_problems(
  manifest : PortManifest,
  present_target_specs : ReadOnlyArray[CapabilityId],
  problems : Array[PortProblem],
) -> Unit {
  let present : Map[String, Bool] = Map([])
  for cap in present_target_specs {
    present[cap.text()] = true
  }
  for entry in manifest.capabilities() {
    if entry.status().required_target() is Some(target) {
      if !present.contains(target.text()) {
        problems.push(MissingTargetSpec(source=entry.source(), target~))
      }
    }
  }
}

///|
/// Evaluate `port status` offline (manifest + target spec presence only).
pub fn evaluate_status(
  repository~ : String,
  manifest_path~ : ManifestPath,
  manifest~ : PortManifest,
  present_target_specs~ : ReadOnlyArray[CapabilityId],
) -> PortReport {
  let problems : Array[PortProblem] = []
  collect_missing_target_problems(manifest, present_target_specs, problems)
  problems.sort_by(PortProblem::compare_canonical)
  {
    command: Status,
    repository,
    manifest_path,
    source: manifest.source(),
    compare: None,
    counts: ParityCounts::of(manifest),
    capabilities: sorted_entries(manifest),
    drift: ReadOnlyArray::from_array([]),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Optional comparison inputs passed to `evaluate_check` when `--compare` is used.
#derive(Eq, Debug)
pub struct CompareSnapshot {
  priv info : CompareInfo
  priv compared_caps : ReadOnlyArray[CapabilityId]
  priv changed_paths : ReadOnlyArray[String]
}

///|
/// Construct a `CompareSnapshot` for `evaluate_check`.
pub fn CompareSnapshot::CompareSnapshot(
  info~ : CompareInfo,
  compared_caps~ : ReadOnlyArray[CapabilityId],
  changed_paths~ : ReadOnlyArray[String],
) -> CompareSnapshot {
  { info, compared_caps, changed_paths, }
}

///|
/// Evaluate `port check` against the pinned source capabilities, target spec presence,
/// and optional `--compare` snapshot.
pub fn evaluate_check(
  repository~ : String,
  manifest_path~ : ManifestPath,
  manifest~ : PortManifest,
  present_target_specs~ : ReadOnlyArray[CapabilityId],
  pinned_source_caps~ : ReadOnlyArray[CapabilityId],
  compare~ : CompareSnapshot? = None,
) -> PortReport {
  let problems : Array[PortProblem] = []
  collect_missing_target_problems(manifest, present_target_specs, problems)

  let pinned_set : Map[String, CapabilityId] = Map([])
  for cap in pinned_source_caps {
    pinned_set[cap.text()] = cap
  }
  let mapped_set : Map[String, Bool] = Map([])
  for entry in manifest.capabilities() {
    let key = entry.source().text()
    mapped_set[key] = true
    if !pinned_set.contains(key) {
      problems.push(UnknownSourceCapability(capability=entry.source()))
    }
  }
  for cap in pinned_source_caps {
    if !mapped_set.contains(cap.text()) {
      problems.push(UnmappedSourceCapability(capability=cap))
    }
  }

  let (compare_info, drift) = match compare {
    None => (None, ReadOnlyArray::from_array([]))
    Some(snapshot) => {
      let entries = if snapshot.info.equals_pin() {
        ReadOnlyArray::from_array([])
      } else {
        classify_drift(
          pinned_source_caps,
          snapshot.compared_caps,
          snapshot.changed_paths,
        )
      }
      for d in entries {
        problems.push(SourceDrift(capability=d.capability(), change=d.change()))
      }
      (Some(snapshot.info), entries)
    }
  }

  problems.sort_by(PortProblem::compare_canonical)
  {
    command: Check,
    repository,
    manifest_path,
    source: manifest.source(),
    compare: compare_info,
    counts: ParityCounts::of(manifest),
    capabilities: sorted_entries(manifest),
    drift,
    problems: ReadOnlyArray::from_array(problems),
  }
}
