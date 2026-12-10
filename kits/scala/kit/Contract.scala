// Mission Control guest kit for Scala. Extension contract version 1.
//
// The requests and the replies of the three exports.

package missioncontrol.kit

/** The request of `outline_v1`.
  *
  * @param mediaType
  *   the media type of the declaration, such as `text/x-team-notes`
  * @param text
  *   the text of the file. A position in it is an index in code points
  */
final case class OutlineRequest(mediaType: String, text: String)

/** The kind of a part. */
enum PartKind:
  case Section(level: Int)
  case Heading(level: Int)
  case Paragraph
  case List
  case ListItem
  case Table
  case CodeBlock
  case Quote
  case Custom(name: String)

/** The place of a part in its file. */
enum Selector:
  /** A range of code points: `start` is the first, and `end` is the one after the last. */
  case TextSpan(start: Int, end: Int)

  /** A value in a named scheme, for a file that is not a text. */
  case Scheme(scheme: String, value: String)

/** A part of an outline.
  *
  * @param title
  *   a section has a title. A heading can have one. No other kind has one
  * @param parts
  *   the parts inside this part, in the order of the file
  */
final case class Part(
    kind: PartKind,
    selector: Selector,
    title: Option[String] = None,
    parts: Option[Seq[Part]] = None
)

/** The reply of `outline_v1`: the parts of the top level, in the order of the file. */
final case class Outline(parts: Seq[Part])

/** A part of the outline of the document of a view.
  *
  * @param key
  *   the key of the part, such as `0.1`
  * @param parent
  *   the key of the part that this part is in. A part of the top level has none
  * @param kind
  *   the name of the kind of the part: `section`, `paragraph`, `list-item`, `code-block` and the others, or the name
  *   of a custom kind as its provider wrote it
  * @param level
  *   the level of a section or of a heading
  * @param start
  *   the first code point of the part. A part with a selector in a named scheme has no range and no lines
  * @param end
  *   the code point after the last code point of the part
  * @param facts
  *   each fact key of the part with its values
  */
final case class ViewPart(
    key: String,
    parent: Option[String],
    kind: String,
    level: Option[Int],
    title: Option[String],
    start: Option[Int],
    end: Option[Int],
    firstLine: Option[Int],
    lastLine: Option[Int],
    facts: Map[String, Seq[String]]
)

/** A line of the text of the document.
  *
  * @param number
  *   the number of the line. The first line has the number 1
  * @param part
  *   the key of the deepest part that has the line. A line outside each part has none
  * @param start
  *   the first code point of the line
  * @param end
  *   the code point after the last code point of the line, before its line end
  */
final case class ViewLine(number: Int, part: Option[String], start: Int, end: Int, text: String)

/** A range of code points inside a part that has facts. */
final case class ViewRange(part: String, start: Int, end: Int, facts: Map[String, Seq[String]])

/** A document as an extension gets it: no path, no identifier and no time.
  *
  * @param facts
  *   the facts about the full document
  */
final case class View(
    facts: Map[String, Seq[String]],
    parts: Seq[ViewPart],
    lines: Seq[ViewLine],
    ranges: Seq[ViewRange]
)

/** The request of `classify_v1`: one document for one classifier rule. */
final case class ClassifyRequest(classifier: String, view: View)

/** A range of code points of the document: `start` is the first, and `end` is the one after the last. */
final case class Span(start: Int, end: Int)

/** A fact about a part, or about a range of code points inside a part.
  *
  * @param part
  *   the key of the part
  * @param span
  *   the range of the fact. A fact without it is about the part
  */
final case class Fact(part: String, key: String, value: String, span: Option[Span] = None)

/** The reply of `classify_v1`. */
final case class ClassifyReply(facts: Seq[Fact])

/** The request of `check_v1`: one document for one rule.
  *
  * @param targets
  *   the keys of the parts that the rule selects, in the order of the outline. Only the request of a rule with a part
  *   selector has them
  */
final case class CheckRequest(rule: String, view: View, targets: Option[Seq[String]])

/** A finding of the rule for the document.
  *
  * @param part
  *   the key of the part of the finding. A finding without it is about the document
  * @param line
  *   the line of the finding. Without it, the finding has the line where its part starts
  * @param hint
  *   what the writer of the document can do
  * @param points
  *   the points that the finding costs, as the text of a number, such as `"2"` or `"0.5"`
  */
final case class Finding(
    message: String,
    part: Option[String] = None,
    line: Option[Int] = None,
    hint: Option[String] = None,
    points: Option[String] = None
)

/** The reply of `check_v1`. */
final case class CheckReply(findings: Seq[Finding])
