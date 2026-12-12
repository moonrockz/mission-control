///|
/// Supported local files of an HTML design or a Markdown review document.
#derive(Eq, Debug)
pub enum ReviewFormat {
  Html
  Markdown
  Style
  Script
  Png
  Jpeg
  Svg
  Webp
  Gif
}

///|
/// The media type for the approved representation.
pub fn ReviewFormat::media_type(self : ReviewFormat) -> String {
  match self {
    Html => "text/html"
    Markdown => "text/markdown"
    Style => "text/css"
    Script => "text/javascript"
    Png => "image/png"
    Jpeg => "image/jpeg"
    Svg => "image/svg+xml"
    Webp => "image/webp"
    Gif => "image/gif"
  }
}

///|
/// A local target relative to one live change. The path includes the
/// workspace prefix and has already passed the portable file name checks.
#derive(Eq, Debug)
pub struct ReviewFile {
  path : AuthoringRelPath
  format : ReviewFormat
}

///|
/// Reasons for refusing a link before opening a file.
#derive(Eq, Debug)
pub enum ReviewLinkProblem {
  OutsideChange
  Unsupported
}

///|
/// Resolve one link from a packet document or a nested page asset. Resolve
/// parent segments against the change, never against a machine directory.
pub fn review_file(
  referring : AuthoringRelPath,
  link : @okf.Link,
) -> Result[ReviewFile, ReviewLinkProblem] {
  let parts = referring.as_str().split("/").map(s => s.to_owned()).collect()
  guard parts is ["openspec", "changes", slug, ..] &&
    parts.length() >= 4 &&
    slug != "archive" &&
    link.kind is Relative else {
    return Err(OutsideChange)
  }
  let raw = @okf.percent_decode(link.path_part())
  guard !raw.is_empty() &&
    !raw.has_prefix("/") &&
    !raw.contains("\\") &&
    !raw.contains(":") else {
    return Err(OutsideChange)
  }
  let base = parts[3:parts.length() - 1].to_owned()
  base.push(raw)
  let normalized = @okf.normalize_path(base.join("/"))
  guard normalized.above == 0 &&
    !normalized.segments.is_empty() &&
    !normalized.segments.iter().any(s => s.has_prefix(".")) else {
    return Err(OutsideChange)
  }
  let relative = normalized.segments.iter().collect().join("/")
  let path = AuthoringRelPath("openspec/changes/\{slug}/\{relative}", Windows) catch {
    _ => return Err(OutsideChange)
  }
  let target = @resource.WorkspacePath(path.as_str()) catch {
    _ => return Err(OutsideChange)
  }
  let format : ReviewFormat = match target.extension_key() {
    ".htm" | ".html" => Html
    ".md" if referring.as_str().has_suffix("/design.html") && raw == "design.md" =>
      Markdown
    ".css" => Style
    ".js" => Script
    ".png" => Png
    ".jpg" | ".jpeg" => Jpeg
    ".svg" => Svg
    ".webp" => Webp
    ".gif" => Gif
    _ => return Err(Unsupported)
  }
  Ok({ path, format, })
}

///|
/// Candidates for local preview assets in ordinary HTML attributes and CSS
/// URLs. Parsing a reference does not authorize a load or execute content.
pub fn page_asset_links(text : String) -> Array[@okf.Link] {
  let links = []
  let mut rest = text[:]
  while !rest.is_empty() && links.length() < 257 {
    lexmatch rest {
      (
        re"<!--|(?i:<script(?:[[:space:]][^>]*)?>)" as tag,
        before=content,
        after=body,
      ) => {
        collect_asset_links(content, links)
        if tag == "<!--" {
          rest = lexmatch body {
            (re"-->", before=_, after=next) => next
            _ => break
          }
        } else {
          collect_asset_links(tag, links)
          rest = lexmatch body {
            (re"(?i:</script[[:space:]]*>)", before=_, after=next) => next
            _ => break
          }
        }
      }
      _ => {
        collect_asset_links(rest, links)
        break
      }
    }
  }
  links
}

///|
fn collect_asset_links(text : StringView, links : Array[@okf.Link]) -> Unit {
  let mut rest = text
  while !rest.is_empty() && links.length() < 257 {
    lexmatch rest {
      (
        re"(?i:(?:src|href)[[:space:]]*=[[:space:]]*|url\([[:space:]]*|@import[[:space:]]+(?:url\([[:space:]]*)?)",
        before=_,
        after=tail,
      ) => {
        let (value, next) = lexmatch tail {
          (re"^\u{22}[^\u{22}]*\u{22}" as quoted, after=more) =>
            (quoted[1:quoted.length() - 1], more)
          (re"^'[^']*'" as quoted, after=more) =>
            (quoted[1:quoted.length() - 1], more)
          (re"^[^ \t\r\n)>]+" as raw, after=more) => (raw, more)
          _ => ("".exact_view(), tail)
        }
        if !value.is_empty() {
          let link = @okf.Link("", value.to_owned())
          if link.kind is Relative {
            links.push(link)
          }
        }
        rest = next
      }
      _ => break
    }
  }
}

///|
/// Identify a snapshot by its files. A second link to a file and the order
/// in which the reader discovered the links do not change the snapshot.
pub fn review_snapshot_id(
  document : AuthoringRelPath,
  content : Bytes,
  files : ArrayView[@app.ReviewFile],
) -> String {
  let by_path : Map[String, String] = Map([])
  for f in files {
    by_path[f.path] = f.fingerprint
  }
  let entries = by_path.to_array()
  entries.sort_by((a, b) => a.0.lexical_compare(b.0))
  entries.push((document.as_str(), raw_byte_fingerprint(content)))
  PolicySignature::from_entries(entries[:]).as_str()
}
