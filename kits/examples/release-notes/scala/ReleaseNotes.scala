// The example extension `release-notes` in Scala.
//
// It is a structure provider for the format of team notes, the classifier of
// the rule `release-note-fixes` and the check of the rule
// `release-note-fix-has-ticket`. Each handler reads only its request, so an
// equal request gives an equal reply.

//> using scala 3.10.0
//> using platform scala-js
//> using jsModuleKind es
//> using file ../../../scala/kit

package releasenotes

import missioncontrol.kit.*
import scala.scalajs.js.annotation.JSExportTopLevel

/** The tickets that are still open. An extension of a team asks its ticket system. The example has a fixed list, so
  * its reply does not change with the time or the network.
  */
private val openTickets = Set("PAY-1042")

/** A block of a note: the first line is its title, and the lines after it are one paragraph. */
private final case class Block(title: String, start: Int, end: Int, bodyStart: Option[Int]):
  def part: Part =
    val paragraph = bodyStart.map(from => Seq(Part(PartKind.Paragraph, Selector.TextSpan(from, end))))
    Part(PartKind.Section(1), Selector.TextSpan(start, end), Some(title), paragraph)

/** The outline of a note. An empty line ends a block. A block whose first line starts with a space or a tab has no
  * title, which is an error.
  */
private def partsOf(text: String): Seq[Part] =
  val parts = Seq.newBuilder[Part]
  var block = Option.empty[Block]
  // The place of the first code point of the line.
  var start = 0
  for (line, index) <- text.split("\n", -1).zipWithIndex do
    val end = start + line.codePointCount(0, line.length)
    block = (block, line) match
      case (Some(open), "") =>
        parts += open.part
        None
      case (None, "") => None
      case (None, _) =>
        if line.startsWith(" ") || line.startsWith("\t") then
          throw IllegalArgumentException(s"line ${index + 1}: no heading")
        Some(Block(line, start, end, None))
      case (Some(open), _) =>
        Some(open.copy(end = end, bodyStart = open.bodyStart.orElse(Some(start))))
    start = end + 1
  block.foreach(open => parts += open.part)
  parts.result()

private val ticketPattern = "^[A-Z]{2,10}-[0-9]{1,9}(?= |$)".r

/** The ticket at the start of a line: two to ten capital letters, a hyphen and one to nine digits, before a space or
  * the end of the line.
  */
private def ticketOf(line: String): Option[String] = ticketPattern.findFirstIn(line)

/** The place and the text of the first line of each part with a range of text, by the key of the part. */
private def firstLines(view: View): Map[String, (Int, String)] =
  val texts = view.lines.reverse.map(line => line.start -> line.text).toMap
  view.parts.flatMap { part =>
    for
      start <- part.start
      text <- texts.get(start)
    yield part.key -> (start, text)
  }.toMap

/** A paragraph that starts with a ticket is a fix, and the ticket is a fact about its range. */
private def factsOf(view: View): Seq[Fact] =
  val lines = firstLines(view)
  for
    part <- view.parts
    if part.kind == "paragraph"
    (start, text) <- lines.get(part.key).toSeq
    ticket <- ticketOf(text).toSeq
    fact <- Seq(
      Fact(part.key, "type", "Fix"),
      Fact(part.key, "ticket", ticket, Some(Span(start, start + ticket.length)))
    )
  yield fact

/** A fix names a ticket, and the ticket is not open. */
private def findingsOf(view: View, targets: Seq[String]): Seq[Finding] =
  val lines = firstLines(view)
  for
    target <- targets
    (_, text) <- lines.get(target).toSeq
    finding <- ticketOf(text) match
      case None => Some(Finding("the fix names no ticket", part = Some(target)))
      case Some(ticket) if openTickets.contains(ticket) =>
        Some(
          Finding(
            s"$ticket is still open",
            part = Some(target),
            hint = Some("Close the ticket or move the fix."),
            points = Some("2")
          )
        )
      case Some(_) => None
  yield finding

object ReleaseNotes:
  @JSExportTopLevel("outline_v1")
  def outlineV1(): Int = outline(request => Outline(partsOf(request.text)))

  @JSExportTopLevel("classify_v1")
  def classifyV1(): Int = classify(request => ClassifyReply(factsOf(request.view)))

  @JSExportTopLevel("check_v1")
  def checkV1(): Int = check { request =>
    // The rule of the example has a part selector, so each of its requests has targets.
    val targets = request.targets.getOrElse(throw IllegalArgumentException("the request has no targets"))
    CheckReply(findingsOf(request.view, targets))
  }
