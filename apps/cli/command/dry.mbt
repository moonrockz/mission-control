///|
/// Show both endpoints and the evidence that changes the recommendation.
fn dry_summary(report : Json) -> String {
  guard report
    is {
      "files": Array(files),
      "change_score": score,
      "coverage": String(coverage),
      "findings": Array(findings),
      "missing": Array(missing),
      "diagnostic": diagnostic,
      ..
    } else {
    return report.stringify()
  }
  let where_at = (location : Json) => {
    guard location
      is {
        "file": Number(index, ..),
        "name": String(name),
        "start": offset,
        ..
      } &&
      files.get(index.to_int())
      is Some({ "path": String(path), "revision": String(revision), .. }) else {
      return location.stringify()
    }
    "\{name} (\{path}@\{revision}, offset \{offset.stringify()})"
  }
  let quality = if score is Null {
    "incomplete"
  } else {
    score.stringify() + "/100"
  }
  let lines = [
    "DRY trial · report only · change score \{quality} · \{coverage} coverage",
  ]
  for finding in findings {
    if finding
      is {
        "status": String(status),
        "focus": focus,
        "target": target,
        "match_confidence": points,
        "reuse_confidence": reuse,
        "action": String(action),
        "evidence": { "dependency": String(direction), .. },
        "debit": debit,
        ..
      } {
      lines.push("\{status} · \{where_at(focus)} → \{where_at(target)}")
      lines.push(
        "  Match \{points.stringify()}/100 · reuse \{reuse.stringify()}/100 · dependency \{direction} · debit \{debit.stringify()} · \{action}",
      )
    }
  }
  if findings.is_empty() {
    lines.push("No matches in the assessed sources.")
  }
  if diagnostic is String(reason) {
    lines.push("Provider · " + reason)
  }
  for gap in missing {
    if gap is { "reason": String(reason), .. } {
      let source = if gap is { "file": Number(index, ..), .. } &&
        files.get(index.to_int())
        is Some({ "path": String(path), "revision": String(revision), .. }) {
        "\{path}@\{revision} · "
      } else {
        ""
      }
      lines.push("Missing · " + source + reason)
    }
  }
  lines.push("Use --format jsonl for evidence, exclusions and call sites.")
  lines.join("\n")
}
