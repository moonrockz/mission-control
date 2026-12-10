// Mission Control guest kit for Scala. Extension contract version 1.
//
// Writes a reply. A reply has each key of the contract by its name and no
// other key, no null value, and each case of a union in the wrapper form.

package missioncontrol.kit

import scala.scalajs.js

/** The writers of the three replies, to the JSON value of a reply. */
object Replies:
  private def obj(fields: (String, js.Any)*): js.Any = js.Dictionary(fields*)

  private def items[Item](values: Seq[Item], item: Item => js.Any): js.Any =
    js.Array(values.map(item)*)

  private def kind(kind: PartKind): js.Any = kind match
    case PartKind.Section(level) => obj("Section" -> obj("level" -> level))
    case PartKind.Heading(level) => obj("Heading" -> obj("level" -> level))
    case PartKind.Custom(name)   => obj("Custom" -> obj("name" -> name))
    case PartKind.Paragraph      => "Paragraph"
    case PartKind.List           => "List"
    case PartKind.ListItem       => "ListItem"
    case PartKind.Table          => "Table"
    case PartKind.CodeBlock      => "CodeBlock"
    case PartKind.Quote          => "Quote"

  private def selector(selector: Selector): js.Any = selector match
    case Selector.TextSpan(start, end)  => obj("TextSpan" -> obj("start" -> start, "end" -> end))
    case Selector.Scheme(scheme, value) => obj("Scheme" -> obj("scheme" -> scheme, "value" -> value))

  private def part(part: Part): js.Any =
    val fields = Seq.newBuilder[(String, js.Any)]
    fields += "kind" -> kind(part.kind)
    part.title.foreach(title => fields += "title" -> title)
    fields += "selector" -> selector(part.selector)
    part.parts.foreach(parts => fields += "parts" -> items(parts, this.part))
    obj(fields.result()*)

  private def fact(fact: Fact): js.Any =
    val fields = Seq.newBuilder[(String, js.Any)]
    fields += "part" -> fact.part
    fact.span.foreach { span =>
      fields += "start" -> span.start
      fields += "end" -> span.end
    }
    fields += "key" -> fact.key
    fields += "value" -> fact.value
    obj(fields.result()*)

  private def finding(finding: Finding): js.Any =
    val fields = Seq.newBuilder[(String, js.Any)]
    finding.part.foreach(part => fields += "part" -> part)
    finding.line.foreach(line => fields += "line" -> line)
    fields += "message" -> finding.message
    finding.hint.foreach(hint => fields += "hint" -> hint)
    finding.points.foreach(points => fields += "points" -> points)
    obj(fields.result()*)

  /** The reply of `outline_v1`. */
  def outline(reply: Outline): js.Any = obj("parts" -> items(reply.parts, part))

  /** The reply of `classify_v1`. */
  def classify(reply: ClassifyReply): js.Any = obj("facts" -> items(reply.facts, fact))

  /** The reply of `check_v1`. */
  def check(reply: CheckReply): js.Any = obj("findings" -> items(reply.findings, finding))
